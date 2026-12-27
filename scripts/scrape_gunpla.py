import requests
from bs4 import BeautifulSoup
import csv
import re
import os
import time
from datetime import datetime, timezone
from email.utils import parsedate_to_datetime

# Target URLs and their default metadata
TARGETS = [
    {
        "grade": "HGUC", "scale": "1/144",
        "url": "https://ja.wikipedia.org/wiki/ハイグレード・ユニバーサルセンチュリー",
        "series_default": ""
    },
    {
        "grade": "MG", "scale": "1/100",
        "url": "https://ja.wikipedia.org/wiki/マスターグレード",
        "series_default": ""
    },
    {
        "grade": "RG", "scale": "1/144",
        "url": "https://ja.wikipedia.org/wiki/リアルグレード",
        "series_default": ""
    },
    {
        "grade": "PG", "scale": "1/60",
        "url": "https://ja.wikipedia.org/wiki/パーフェクトグレード",
        "series_default": ""
    },
    {
        "grade": "EG", "scale": "1/144",
        "url": "https://ja.wikipedia.org/wiki/ENTRY_GRADE",
        "series_default": ""
    }
    # RE/100は単独の記事がなく、「ガンプラの一覧」に表ではない形で載っているため対象外
]

import os
# Use relative path (works in GitHub Actions too)
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
CSV_PATH = os.path.join(SCRIPT_DIR, "..", "gunpla_catalog.csv")

# Wikipediaの利用ルールに沿った取得
# https://foundation.wikimedia.org/wiki/Policy:Wikimedia_Foundation_User-Agent_Policy
# https://wikitech.wikimedia.org/wiki/Robot_policy
# ブラウザを装わず自動プログラムと名乗り、1ページずつ間隔を空け、
# 混雑の応答には相手が指定した秒数だけ待ってから再試行する。
BOT_CONTACT = os.environ.get("WIKI_BOT_CONTACT", "").strip()  # 連絡先（公開してよいURLなど）
USER_AGENT = "GunplaCatalogBot/1.0" + (f" ({BOT_CONTACT})" if BOT_CONTACT else "") + f" python-requests/{requests.__version__}"
PAGE_INTERVAL = 10     # ページごとの間隔（秒）
MAX_ATTEMPTS = 3       # 1ページあたりの試行回数
WAIT_BUDGET = 600      # 再試行のために待つ時間の合計の上限（秒）
_waited = 0
_last_request = None
_stopped = False        # 断られ続けたら、残りのページにもアクセスしない

def retry_delay(response, attempt):
    """Retry-After（秒または日時）を優先し、なければ30秒から倍々に延ばす"""
    value = (response.headers.get("Retry-After") or "").strip() if response is not None else ""
    if value.isdigit():
        return max(int(value), PAGE_INTERVAL)
    if value:
        try:
            until = parsedate_to_datetime(value)
            return max((until - datetime.now(timezone.utc)).total_seconds(), PAGE_INTERVAL)
        except (TypeError, ValueError):
            pass
    return 30 * 2 ** (attempt - 1)

def get_soup(url):
    global _waited, _last_request, _stopped
    if _stopped:
        print(f"Skipped {url}: Wikipedia asked us to back off.")
        return None
    for attempt in range(1, MAX_ATTEMPTS + 1):
        if _last_request is not None:
            time.sleep(max(0, PAGE_INTERVAL - (time.monotonic() - _last_request)))
        response = None
        try:
            response = requests.get(url, headers={"User-Agent": USER_AGENT, "Accept-Encoding": "gzip"}, timeout=30)
            response.raise_for_status()
            return BeautifulSoup(response.content, 'html.parser')
        except requests.RequestException as e:
            print(f"Error fetching {url} (attempt {attempt}/{MAX_ATTEMPTS}): {e}")
            # 404や403などは、待っても変わらないので再試行しない
            if response is not None and response.status_code != 429 and response.status_code < 500:
                return None
        finally:
            _last_request = time.monotonic()
        throttled = response is not None and response.status_code == 429
        if attempt == MAX_ATTEMPTS:
            _stopped = throttled
            return None
        delay = retry_delay(response, attempt)
        if _waited + delay > WAIT_BUDGET:
            print(f"  Giving up: asked to wait {delay:.0f}s, over the remaining budget.")
            _stopped = throttled
            return None
        print(f"  Waiting {delay:.0f}s before retrying...")
        time.sleep(delay)
        _waited += delay

def normalize_text(text):
    if not text: return ""
    # Remove citations like [1], [注 1]
    text = re.sub(r'\[.*?\]', '', text)
    # Remove explicit sales type markers if any (though we remove specific one later)
    text = text.replace("【抽選販売】", "").replace("【一般販売】", "")
    return text.strip()

def extract_year(date_str):
    # Try to find YYYY年
    match = re.search(r'(\d{4})年', date_str)
    if match:
        return match.group(1)
    # Try YYYY.MM
    match = re.search(r'(\d{4})\.', date_str)
    if match:
        return match.group(1)
    return ""

# 表の見出し行に入っている作品名（商品名ではない）
SERIES_HEADINGS = {
    "機動戦士ガンダム", "機動戦士ガンダム MSV", "機動戦士Zガンダム", "機動戦士ガンダムZZ",
    "機動戦士ガンダムUC", "機動戦士ガンダムNT", "機動戦士Vガンダム",
    "機動戦士クロスボーン・ガンダム", "ADVANCE OF Z ティターンズの旗のもとに",
}

REMOVED_TITLES_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "removed_titles.txt")

def load_removed_titles():
    """重複として削除済みの商品名（別の表記の行がカタログに残っている）"""
    with open(REMOVED_TITLES_PATH, 'r', encoding='utf-8') as f:
        return {line.strip() for line in f if line.strip() and not line.startswith('#')}

def is_not_product(title):
    """セル結合で列がずれ、発売月や作品名を商品名として拾ったものを除く"""
    if re.match(r'^\d{4}年(\d{1,2}月)?(\d{1,2}日)?$', title):
        return True
    return title.replace("Ζ", "Z") in SERIES_HEADINGS  # ギリシャ文字のゼータ表記も対象

def scrape_page(target):
    soup = get_soup(target["url"])
    if not soup: return []
    
    items = []
    print(f"Scraping {target['grade']} from {target['url']}...")
    
    # Tables are usually class "wikitable"
    tables = soup.find_all('table', class_='wikitable')
    
    for table in tables:
        # Check headers to see if it looks like a product list
        headers = [th.get_text(strip=True) for th in table.find_all('th')]
        if not headers: continue
        
        # Heuristic: headers should contain "No" or "No." or "製品名" or "商品名" or "発売"
        header_text = "".join(headers)
        if "No" not in header_text and "製品名" not in header_text and "商品名" not in header_text and "発売" not in header_text:
            continue
            
        rows = table.find_all('tr')
        for row in rows:
            cells = row.find_all('td')
            if not cells: continue
            
            # Map columns loosely based on position
            # Usually: No | Product Name | Price | Date | ...
            # Or: No | Product Name | Date | ...
            
            # Find title (usually linked or in 2nd col)
            title = ""
            date_str = ""
            
        # Identify columns
        title_idx = -1
        date_idx = -1
        
        for i, h in enumerate(headers):
            if "製品名" in h or "商品名" in h or "機体名" in h:
                title_idx = i
            elif "発売" in h:
                date_idx = i
        
        rows = table.find_all('tr')
        for row in rows:
            cells = row.find_all('td')
            if not cells: continue
            
            # If explicit headers didn't work, try heuristics on the row
            current_title = ""
            current_date = ""
            
            if title_idx != -1 and title_idx < len(cells):
                 current_title = normalize_text(cells[title_idx].get_text())
            else:
                # Heuristic: Find first cell with Japanese text that isn't price
                for cell in cells:
                    txt = normalize_text(cell.get_text())
                    # Check if contains Kana/Kanji
                    if re.search(r'[ァ-ン一-龥]', txt) and "円" not in txt and "月" not in txt and "年" not in txt:
                        current_title = txt
                        break
                # Fallback: Col 1 (index 1) if Col 0 is Number
                if not current_title and len(cells) >= 2:
                     current_title = normalize_text(cells[1].get_text())

            if date_idx != -1 and date_idx < len(cells):
                current_date = normalize_text(cells[date_idx].get_text())
            else:
                 # Heuristic date
                 for cell in cells:
                    txt = cell.get_text()
                    if "年" in txt:
                        current_date = normalize_text(txt)
                        break

            if not current_title or len(current_title) < 2: continue
            if "円" in current_title: continue 
            if is_not_product(current_title): continue
            
            # Check if title looks like a model number only (e.g. "MS-06")
            # If matches pattern like "MS-06" or "RX-78-2" and has no Japanese, try to find better
            if re.match(r'^[A-Za-z0-9\-\s]+$', current_title):
                 for cell in cells:
                     txt = normalize_text(cell.get_text())
                     # Look for Japanese text that is NOT the current title
                     if txt != current_title and re.search(r'[ァ-ン一-龥]', txt) and "円" not in txt and "年" not in txt:
                        current_title = txt
                        break

            year = extract_year(current_date)
            
            # Format Title with Year: "Title (YYYY)"
            final_title = current_title
            if year:
                final_title = f"{current_title} ({year})"
            
            item = {
                "jan": "", # Scraped data usually lacks JAN
                "title": final_title,
                "maker": "BANDAI SPIRITS",
                "series": target["series_default"], # 不明なら空欄（normalize_series.py が商品名から補完）
                "grade": target["grade"],
                "scale": target["scale"]
            }
            items.append(item)
            
    print(f"  Found {len(items)} items.")
    return items

def main():
    # 1. Load existing
    existing_items = {}
    if os.path.exists(CSV_PATH):
        with open(CSV_PATH, 'r', encoding='utf-8') as f:
            reader = csv.DictReader(f)
            for row in reader:
                # Key validation: use title as key
                key = row.get('title', '').strip()
                if key:
                    existing_items[key] = row
    
    removed_titles = load_removed_titles()
    print(f"Existing items: {len(existing_items)}")
    
    # 2. Scrape
    new_count = 0
    scraped_total = 0
    
    missed = []
    for target in TARGETS:
        scraped = scrape_page(target)
        scraped_total += len(scraped)
        if not scraped: missed.append(target["grade"])
        
        for item in scraped:
            key = item['title'].strip()
            if key in removed_titles: continue
            # Simple duplicate check
            if key not in existing_items:
                existing_items[key] = item
                new_count += 1
            else:
                # Update existing if needed? For now, prefer existing to keep JANs if present
                pass

    print(f"Total Scraped: {scraped_total}")
    print(f"New Items Added: {new_count}")
    if missed:
        # "::warning::" はGitHub Actionsの実行結果に警告として表示される
        print(f"::warning::Wikipedia pages not read: {', '.join(missed)}")
    print(f"Total Database: {len(existing_items)}")
    
    # 3. Save
    fieldnames = ['jan', 'title', 'maker', 'series', 'grade', 'scale']
    
    # Sort by Grade then Title for tidiness
    sorted_items = sorted(existing_items.values(), key=lambda x: (x.get('grade', ''), x.get('title', '')))
    
    with open(CSV_PATH, 'w', encoding='utf-8', newline='') as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        for item in sorted_items:
            # Ensure all fields exist
            row = {k: item.get(k, '') for k in fieldnames}
            writer.writerow(row)
            
    print("CSV Update Complete.")

if __name__ == "__main__":
    main()
