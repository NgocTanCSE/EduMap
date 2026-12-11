# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

import datetime
import os
import sys
from urllib.parse import quote

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from db_utils import (
    get_conn, upsert_rows, Jsonb, ensure_column,
    fetch_html, fetch_og_image, make_session, pick_image_urls,
)
from crawl_scope import crawl_years, in_year_scope
from news_sources import (
    NEWS_FEEDS, GOOGLE_NEWS_FEEDS, GNEWS_BASE, GNEWS_FRESH_WINDOW, province_place,
    parse_feed, classify, matched_keywords, strip_html, competition_key,
    competition_title,
)
from tavily_parse import clean_text, extract_deadline

MAX_PER_FEED = int(os.getenv("NEWS_MAX_PER_FEED", "80"))
MAX_TOTAL = int(os.getenv("NEWS_MAX_TOTAL", "400"))
OG_IMAGE_BUDGET = int(os.getenv("NEWS_OG_IMAGE_BUDGET", "40"))
MAX_SCHOLARSHIPS = int(os.getenv("NEWS_MAX_SCHOLARSHIPS", "120"))
MAX_GNEWS_QUERIES = int(os.getenv("NEWS_GNEWS_QUERIES", str(len(GOOGLE_NEWS_FEEDS))))
MAX_GNEWS_PER_QUERY = int(os.getenv("NEWS_GNEWS_PER_QUERY", "60"))
# Tin cũ hơn mốc này không được đưa vào bảng job/hackathon: người dùng mở bản đồ
# cần cơ hội còn hiệu lực, không phải thông báo tuyển dụng của năm ngoái.
FRESH_DAYS = int(os.getenv("NEWS_FRESH_DAYS", "120"))
ENABLED_FEEDS = [
    s.strip().lower()
    for s in os.getenv("NEWS_FEEDS", "").split(",")
    if s.strip()
]

NOW = datetime.datetime.now(datetime.timezone.utc)
FRESH_CUTOFF = NOW - datetime.timedelta(days=FRESH_DAYS)


def _provenance(url: str, published) -> str:
    day = (published or NOW).date().isoformat()
    return f"Nguồn chính thức: {url} · Kiểm chứng: {day}"


def _deadline_from(text: str):
    raw = extract_deadline(text or "")
    if not raw:
        return None
    for fmt in ("%Y-%m-%d", "%d/%m/%Y", "%d-%m-%Y", "%d %b %Y", "%d/%m/%y"):
        try:
            return datetime.datetime.strptime(raw.strip(), fmt)
        except (ValueError, AttributeError):
            continue
    return None


def _scholarship_row(item: dict) -> dict:
    url = item["url"]
    published = item["published_at"]
    summary = clean_text(item.get("summary") or "")[:1500]
    description = summary or item["title"]
    description = f"{description}\n\n{_provenance(url, published)}"
    deadline = _deadline_from(summary)
    return {
        "title": item["title"][:255],
        "description": description[:4000],
        "provider": item["source_name"][:255],
        "location": None,
        "value_amount": None,
        "deadline": deadline,
        "image_url": (item.get("images") or [None])[0],
        "eligibility_criteria": Jsonb({
            "source": url,
            "feed": item["source_id"],
            "category": item.get("category") or "",
            "keywords": matched_keywords(item["title"] + " " + summary),
        }),
        "source_url": url,
        "published_at": published,
        "apply_url": url,
        "status": "active",
    }


def _post_row(item: dict, bucket: str) -> dict:
    url = item["url"]
    published = item["published_at"]
    summary = clean_text(item.get("summary") or "")[:2500]
    content = summary or item["title"]
    content = f"{content}\n\n{_provenance(url, published)}"
    tag = "cuocthi" if bucket == "competition" else "taitro"
    return {
        "title": item["title"][:255],
        "source": item["source_id"],
        "content": content[:6000],
        "media_urls": Jsonb(pick_image_urls(item.get("images") or [], limit=3)),
        "tags": Jsonb([tag, "news", item["source_id"]]),
        "like_count": 0,
        "comment_count": 0,
        "status": "active",
        "pinned": False,
        "location_scope": "vietnam",
        "source_url": url,
        "published_at": published,
    }


def _event_row(item: dict) -> dict:
    """Tin sự kiện/hội thảo → bảng `events`. Ngày bắt đầu không xác định thì bỏ
    dòng (cột NOT NULL) — không bịa ngày (§27)."""
    published = item["published_at"]
    summary = clean_text(item.get("summary") or "")[:2500]
    content = f"{summary or item['title']}\n\n{_provenance(item['url'], published)}"
    # `chk_events_dates` trên production yêu cầu end_date > start_date, nên cộng
    # 1 ngày thay vì đặt bằng nhau (sự kiện tin tức coi như diễn ra trong ngày).
    start = published
    end = start + datetime.timedelta(days=1)
    return {
        "title": item["title"][:255],
        "description": content[:6000],
        "type": "news",
        "start_date": start,
        "end_date": end,
        "status": "upcoming",
        "source_url": item["url"],
        "published_at": published,
    }


def _hackathon_row(item: dict) -> dict:
    published = item["published_at"]
    summary = clean_text(item.get("summary") or "")[:2500]
    content = f"{summary or item['title']}\n\n{_provenance(item['url'], published)}"
    return {
        # Tiêu đề đã bóc hậu tố toà soạn/emoji: `title` là khoá upsert nên nhờ đó
        # 6 trang xã đăng lại cùng một cuộc thi chỉ tạo 1 dòng (§26).
        "title": competition_title(item["title"]),
        "description": content[:6000],
        "start_date": published,
        "end_date": published + datetime.timedelta(days=1),
        "status": "upcoming",
    }


def _internship_row(item: dict) -> dict:
    published = item["published_at"]
    summary = clean_text(item.get("summary") or "")[:2500]
    content = f"{summary or item['title']}\n\n{_provenance(item['url'], published)}"
    return {
        "title": item["title"][:255],
        "description": content[:6000],
        "field": "general",
        "status": "open",
    }


def _job_row(item: dict) -> dict:
    published = item["published_at"]
    summary = clean_text(item.get("summary") or "")[:2500]
    content = f"{summary or item['title']}\n\n{_provenance(item['url'], published)}"
    place = province_place(item["title"])
    return {
        "title": item["title"][:255],
        "description": content[:6000],
        "company_name": item.get("source_name") or item.get("source_id") or "Báo giáo dục",
        # `_job_row` chỉ được gọi khi tiêu đề đã neo được vào tỉnh (xem `crawl`),
        # nên "Việt Nam" ở đây chỉ là lưới an toàn — backend bỏ ghim nếu không
        # xác định được địa danh thay vì bịa toạ độ (§26).
        "location": place or "Việt Nam",
        "location_scope": "dong_nai" if place else "vietnam",
        "job_type": "full_time",
        "status": "active",
    }


def _wants_feed(source_id: str) -> bool:
    return not ENABLED_FEEDS or source_id in ENABLED_FEEDS


def crawl():
    """Read Vietnamese education RSS feeds and keep scholarship / competition /
    sponsorship articles.

    Every kept row carries ``source_url`` + ``published_at`` + the publisher in
    ``provider``/``source`` — nothing is generated, only articles that really
    exist are stored. ``[]`` is returned when every feed is unreachable.
    """
    session = make_session()
    scholarships = {}
    posts = {}
    events = {}
    hackathons = {}
    internships = {}
    jobs = {}
    seen_urls = set()
    og_used = 0
    per_feed_stats = {}

    for feed in NEWS_FEEDS:
        if not _wants_feed(feed["id"]):
            continue
        if len(scholarships) + len(posts) >= MAX_TOTAL:
            break
        kept = 0
        scanned = 0
        for feed_url in feed["urls"]:
            xml = fetch_html(session, feed_url)
            if not xml:
                print(f"  [news] {feed['id']} unreachable: {feed_url}")
                continue
            items = parse_feed(xml, feed["id"], feed["name"])
            scanned += len(items)
            for item in items:
                if kept >= MAX_PER_FEED:
                    break
                if item["url"] in seen_urls:
                    continue
                published = item.get("published_at")
                if published and not in_year_scope(published.date().isoformat()):
                    continue
                bucket = classify(item["title"], item.get("summary") or "")
                if bucket is None:
                    continue
                if not item.get("images") and og_used < OG_IMAGE_BUDGET:
                    og_used += 1
                    og = fetch_og_image(session, item["url"])
                    if og:
                        item["images"] = [og]
                seen_urls.add(item["url"])
                if bucket == "scholarship":
                    if len(scholarships) < MAX_SCHOLARSHIPS:
                        scholarships[item["url"]] = _scholarship_row(item)
                        kept += 1
                elif bucket == "internship":
                    internships[item["url"]] = _internship_row(item)
                    kept += 1
                elif bucket == "job":
                    jobs[item["url"]] = _job_row(item)
                    kept += 1
                elif bucket == "event":
                    events[item["url"]] = _event_row(item)
                    kept += 1
                else:
                    # Cuộc thi chỉ thành ghim khi neo được vào địa danh trong
                    # tỉnh (backend dùng cùng quy tắc trên title+description);
                    # tin toàn quốc vẫn vào bảng `posts` nhưng không lên bản đồ.
                    if bucket == "competition" and province_place(
                        f"{item['title']} {item.get('summary') or ''}"
                    ):
                        hackathons[competition_key(item["title"])] = _hackathon_row(item)
                    posts[item["url"]] = _post_row(item, bucket)
                    kept += 1
        per_feed_stats[feed["id"]] = {"scanned": scanned, "kept": kept}
        print(f"  [news] {feed['id']}: scanned={scanned} kept={kept}")

    gnews_scanned = 0
    for query in GOOGLE_NEWS_FEEDS[:MAX_GNEWS_QUERIES]:
        # `when:` giới hạn khoảng thời gian → ưu tiên tin mới thay vì cả lưu trữ.
        url = GNEWS_BASE + quote(f"{query} when:{GNEWS_FRESH_WINDOW}")
        xml = fetch_html(session, url)
        if not xml:
            print(f"  [news] [gnews] unreachable: {query}")
            continue
        items = parse_feed(xml, "gnews", "Google Tin tức")
        gnews_scanned += len(items)
        kept = 0
        for item in items:
            if kept >= MAX_GNEWS_PER_QUERY:
                break
            if item["url"] in seen_urls:
                continue
            published = item.get("published_at")
            if published and not in_year_scope(published.date().isoformat()):
                continue
            if published and published < FRESH_CUTOFF:
                continue
            bucket = classify(item["title"], item.get("summary") or "")
            if bucket is None:
                continue
            # Google News trả cả tin ngoài tỉnh cho query "… Đồng Nai". Job và
            # cuộc thi phải neo được vào một địa danh trong tỉnh, nếu không thì
            # bản đồ không có chỗ đặt ghim (§26) — bỏ ngay từ đây thay vì lưu
            # rồi để backend lọc.
            #
            # Job neo theo **tiêu đề** (giống backend): summary của một bài ở
            # Hà Nội có thể nhắc "chi nhánh Đồng Nai" và ghim sẽ nằm sai tỉnh.
            if bucket == "job":
                if not province_place(item["title"]):
                    continue
            elif bucket == "competition":
                if not province_place(f"{item['title']} {item.get('summary') or ''}"):
                    continue
            seen_urls.add(item["url"])
            if bucket == "scholarship":
                if len(scholarships) < MAX_SCHOLARSHIPS:
                    scholarships[item["url"]] = _scholarship_row(item)
                    kept += 1
            elif bucket == "internship":
                internships[item["url"]] = _internship_row(item)
                kept += 1
            elif bucket == "job":
                jobs[item["url"]] = _job_row(item)
                kept += 1
            elif bucket == "event":
                events[item["url"]] = _event_row(item)
                kept += 1
            else:
                if bucket == "competition":
                    hackathons[competition_key(item["title"])] = _hackathon_row(item)
                posts[item["url"]] = _post_row(item, bucket)
                kept += 1
        print(f"  [news] [gnews] '{query[:45]}' → scanned={len(items)} kept={kept}")

    print(f"  [news] feeds={per_feed_stats}")
    print(f"  [news] gnews_scanned={gnews_scanned} "
          f"scholarships={len(scholarships)} posts={len(posts)} "
          f"events={len(events)} hackathons={len(hackathons)} "
          f"internships={len(internships)} jobs={len(jobs)} og_images={og_used}")
    return {
        "scholarships": list(scholarships.values()),
        "posts": list(posts.values()),
        "events": list(events.values()),
        "hackathons": list(hackathons.values()),
        "internships": list(internships.values()),
        "jobs": list(jobs.values()),
    }


def run():
    print("news_crawler: start")
    print(f"  [scope] crawl_years={crawl_years()}")
    batches = crawl()
    if not any(batches.values()):
        print("news_crawler: 0 rows (feeds unreachable — graceful)")
        return
    conn = get_conn()
    try:
        ensure_column(conn, "scholarships", "image_url", "TEXT")
        ensure_column(conn, "scholarships", "source_url", "TEXT")
        ensure_column(conn, "scholarships", "published_at", "TIMESTAMP WITH TIME ZONE")
        ensure_column(conn, "posts", "source", "TEXT")
        ensure_column(conn, "posts", "source_url", "TEXT")
        ensure_column(conn, "posts", "published_at", "TIMESTAMP WITH TIME ZONE")
        ensure_column(conn, "posts", "location_scope", "TEXT")
        ensure_column(conn, "jobs", "location_scope", "TEXT")
        if batches.get("scholarships"):
            r = upsert_rows(conn, "scholarships", batches["scholarships"], ["title"])
            print(f"news_crawler: scholarships {r}")
        if batches.get("posts"):
            r = upsert_rows(conn, "posts", batches["posts"], ["title", "source"])
            print(f"news_crawler: posts {r}")
        if batches.get("events"):
            r = upsert_rows(conn, "events", batches["events"], ["title"])
            print(f"news_crawler: events {r}")
        if batches.get("hackathons"):
            r = upsert_rows(conn, "hackathons", batches["hackathons"], ["title"])
            print(f"news_crawler: hackathons {r}")
        if batches.get("internships"):
            r = upsert_rows(conn, "internships", batches["internships"], ["title"])
            print(f"news_crawler: internships {r}")
        if batches.get("jobs"):
            r = upsert_rows(conn, "jobs", batches["jobs"], ["title", "company_name"])
            print(f"news_crawler: jobs {r}")
    finally:
        conn.close()


if __name__ == "__main__":
    run()