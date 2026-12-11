# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

from __future__ import annotations

import html as _html
import os
import re
import email.utils
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional
from xml.etree import ElementTree as ET

from db_utils import image_from_html, pick_image_urls

NEWS_FEEDS: List[Dict[str, Any]] = [
    {
        "id": "tienphong",
        "name": "Báo Tiền Phong",
        "domain": "tienphong.vn",
        "urls": [
            "https://tienphong.vn/rss/giao-duc.rss",
            "https://tienphong.vn/rss/ban-doc.rss",
        ],
    },
    {
        "id": "dantri",
        "name": "Báo Dân trí",
        "domain": "dantri.com.vn",
        "urls": [
            "https://dantri.com.vn/rss/giao-duc.rss",
        ],
    },
    {
        "id": "thanhnien",
        "name": "Báo Thanh Niên",
        "domain": "thanhnien.vn",
        "urls": [
            "https://thanhnien.vn/rss/giao-duc.rss",
        ],
    },
    {
        "id": "tuoitre",
        "name": "Báo Tuổi Trẻ",
        "domain": "tuoitre.vn",
        "urls": [
            "https://tuoitre.vn/rss/giao-duc.rss",
        ],
    },
    {
        "id": "vnexpress",
        "name": "VnExpress",
        "domain": "vnexpress.net",
        "urls": [
            "https://vnexpress.net/rss/giao-duc.rss",
        ],
    },
    {
        "id": "vietnamnet",
        "name": "VietnamNet",
        "domain": "vietnamnet.vn",
        "urls": [
            "https://vietnamnet.vn/giao-duc.rss",
        ],
    },
    {
        "id": "vietnamplus",
        "name": "VietnamPlus (TTXVN)",
        "domain": "vietnamplus.vn",
        "urls": [
            "https://www.vietnamplus.vn/rss/giao-duc.rss",
        ],
    },
    {
        "id": "giaoducthoidai",
        "name": "Giáo dục & Thời đại",
        "domain": "giaoducthoidai.vn",
        "urls": [
            "https://giaoducthoidai.vn/rss/home.rss",
        ],
    },
]

# Google News RSS — KHÔNG cần API key (thay cho Tavily đang 401). Mỗi query trả
# ~100 tin; `classify()` lọc ra scholarship/competition/job/internship/event.
# `location` của tin vùng được neo theo địa danh nhắc trong tiêu đề (xem
# `province_place`) để bản đồ vẽ ghim đúng chỗ.
GNEWS_BASE = "https://news.google.com/rss/search?hl=vi&gl=VN&ceid=VN:vi&q="

GOOGLE_NEWS_FEEDS: List[str] = [
    # Cổng thông tin tỉnh + báo địa phương: tin mời nộp hồ sơ thật, đúng địa bàn.
    "site:dongnai.gov.vn tuyển dụng",
    "site:baodongnai.com.vn tuyển dụng",
    "thông báo tuyển dụng Đồng Nai",
    "tuyển dụng lao động Đồng Nai",
    "tuyển dụng viên chức Đồng Nai",
    "tuyển dụng giáo viên Đồng Nai",
    "tuyển dụng Biên Hòa",
    "tuyển dụng Long Thành",
    "tuyển dụng lao động Bình Dương",
    "tuyển dụng viên chức Bà Rịa Vũng Tàu",
    # Cuộc thi — query theo địa bàn tỉnh (Đồng Nai + Bình Dương + BR–VT).
    # Google News trả cả tin ngoài tỉnh, `crawl()` chỉ giữ tin neo được địa danh.
    "site:dongnai.gov.vn cuộc thi",
    "cuộc thi Đồng Nai",
    "hội thi Đồng Nai",
    "cuộc thi khoa học kỹ thuật Đồng Nai",
    "robotics Đồng Nai",
    "cuộc thi STEM Đồng Nai",
    "khởi nghiệp Đồng Nai",
    "cuộc thi Bình Dương",
    "cuộc thi Vũng Tàu",
    # Cuộc thi toàn quốc — vẫn hữu ích cho bảng `posts`, không lên bản đồ.
    "hackathon Việt Nam 2026",
    "khởi động cuộc thi khởi nghiệp",
]

# Google News hỗ trợ toán tử `when:` (h/d/w/m) — dùng để chỉ lấy tin gần đây
# thay vì cả kho lưu trữ. Tin cũ vẫn hữu ích nhưng không phải "tin mới".
GNEWS_FRESH_WINDOW = os.getenv("NEWS_GNEWS_WINDOW", "60d")

SCHOLARSHIP_KEYWORDS = (
    "học bổng", "miễn học phí", "quỹ học bổng", "trao học bổng",
    "cấp học bổng", "hỗ trợ học phí", "xét học bổng",
)

# Chỉ cuộc thi **học thuật / công nghệ / khởi nghiệp** — bản đồ giáo dục không
# phải chỗ liệt kê thi hát, thi ảnh, thiết kế Giáng sinh.
#
# "ai " (trí tuệ nhân tạo) không thể để dạng chuỗi con: nó khớp trong
# "Đồng N**ai**", "Hà N**ai**"… và biến mọi tin Đồng Nai thành cuộc thi AI.
# Dùng regex có ranh giới từ cho riêng nó.
COMPETITION_KEYWORDS = (
    "hackathon", "olympic", "robotics", "robot", "stem", "khởi nghiệp",
    "lập trình", "khoa học kỹ thuật", "khoa học, kỹ thuật", "công nghệ",
    "trí tuệ nhân tạo", "data science", "tranh biện", "hùng biện",
    "sáng tạo trẻ", "ý tưởng khởi nghiệp", "startup", "khoa học",
)

# "AI" / "AI" đứng riêng (không dính chữ khác).
COMPETITION_AI_RE = re.compile(r"(?:^|[^\w])ai(?:$|[^\w])", re.IGNORECASE)

# Cần động từ thể hiện cuộc thi **đang mở** — "khởi động dự án" hay "phát động
# ủng hộ quỹ" không phải cuộc thi, nên phải có thêm một danh từ cuộc thi.
COMPETITION_NOUNS = (
    "cuộc thi", "hội thi", "kỳ thi", "hackathon", "challenge",
    "olympic", "robotics", "giải thưởng",
)

COMPETITION_CALL_PHRASES = (
    "phát động", "khởi động", "khởi tranh", "mời tham gia", "mở đơn",
    "đăng ký dự thi", "nhận bài thi", "bắt đầu nhận", "tổ chức cuộc thi",
    "sân chơi", "dự thi", "tham gia cuộc thi",
    "tham gia hội thi", "tham dự cuộc thi", "đang mở", "nhận đăng ký",
    "mở đăng ký", "mở cổng đăng ký", "chính thức khởi động", "mở đơn đăng ký",
    "bắt đầu khởi tranh", "nhận hồ sơ dự thi",
)

# Tín hiệu "cuộc thi đang diễn ra" chỉ dùng cho tin **đã neo được vào địa danh
# trong tỉnh** — "Sôi nổi cuộc thi Robotics và Ngày hội STEM thành phố Đồng Nai"
# là cuộc thi thật của tỉnh nhưng không có động từ mời tham gia nào ở trên.
# Tin toàn quốc vẫn phải qua COMPETITION_CALL_PHRASES (chặt hơn).
#
# Cố ý KHÔNG có "thu hút" / "quy tụ": đó là cụm của tin **tường thuật**
# ("Tuần thi thứ hai … thu hút 58.786 người tham gia"), không phải tin mời dự thi.
COMPETITION_LOCAL_SIGNALS = COMPETITION_CALL_PHRASES + (
    "sôi nổi", "sôi động", "khai mạc", "tổ chức",
)

# Cuộc thi không thuộc giáo dục — chỉ cần danh từ + tín hiệu là đủ để lọt, nên
# phải chặn riêng: thi hát, thi ảnh, thiết kế Giáng sinh, viết thư UPU…
COMPETITION_NON_EDU_PHRASES = (
    "giọng hát", "ca hát", "thi hát", "hát hay", "âm nhạc", "nhạc trịnh",
    "nhiếp ảnh", "thi ảnh", "ảnh đẹp", "giáng sinh", "viết thư upu", "upu",
    "hoa hậu", "người đẹp", "sắc đẹp", "thời trang", "khiêu vũ", "nấu ăn",
    "vẽ tranh", "hội họa", "văn nghệ", "thể thao", "bóng đá", "marathon",
    # Kỳ thi lấy kết quả (tốt nghiệp, tuyển sinh, đánh giá năng lực) và kỳ thi
    # tuyển dụng không phải cuộc thi mời đăng ký — không ghim lên bản đồ.
    "tốt nghiệp", "tuyển sinh", "đánh giá năng lực", "điểm chuẩn",
    "tuyển dụng", "công chức", "viên chức",
)

SPONSORSHIP_KEYWORDS = (
    "tài trợ", "nhà tài trợ", "đồng hành", "trao tặng",
    "học sinh nghèo", "vượt khó", "quỹ hỗ trợ",
)

# Bucket mở rộng: RSS báo VN có rất nhiều tin sự kiện/tuyển sinh/việc làm mà
# classifier cũ (chỉ 3 nhóm) bỏ hết → events/hackathons/internships/jobs trống.
EVENT_KEYWORDS = (
    "hội thảo", "toạ đàm", "tọa đàm", "ngày hội tuyển sinh",
    "tư vấn tuyển sinh", "triển lãm giáo dục", "workshop",
    "diễn đàn giáo dục", "lễ trao bằng", "khai mạc hội nghị",
)

INTERNSHIP_KEYWORDS = (
    "thực tập sinh", "chương trình thực tập", "tuyển thực tập",
    "cơ hội thực tập", "kỳ thực tập", "internship",
    "sinh viên thực tập", "thực hành nghề",
)

JOB_KEYWORDS = (
    "tuyển dụng", "việc làm", "cơ hội việc làm", "tuyển nhân viên",
    "tuyển giáo viên", "tuyển giảng viên", "thông tin tuyển dụng",
    "ngày hội việc làm", "kết nối việc làm",
    # Không chứa "tuyển dụng" nhưng vẫn là tin mời nộp hồ sơ.
    "cần tuyển", "đang tuyển", "chiêu mộ", "tuyển gấp",
)

# Cụm chỉ có trong **tin mời nộp hồ sơ** — một bài báo *về* thị trường lao động
# hay một vụ án tuyển dụng cũng chứa "tuyển dụng", nên không đủ để ghim.
JOB_OFFER_PHRASES = (
    "thông báo tuyển dụng", "tuyển dụng viên chức", "tuyển dụng lao động",
    "tuyển dụng nhân sự", "tuyển dụng nhân lực", "tuyển dụng nhân viên",
    "tuyển dụng giáo viên", "tuyển dụng giảng viên", "tuyển dụng cán bộ",
    "tuyển dụng công chức", "tuyển nhân viên", "tuyển giáo viên",
    "tuyển lao động", "tuyển gấp", "cần tuyển", "đang tuyển", "chiêu mộ",
    "mời ứng tuyển", "nhận hồ sơ",
)

# "tuyển dụng 5 giáo viên" / "cần tuyển 3 giảng viên" — cụm offer có số lượng
# chen giữa nên không khớp JOB_OFFER_PHRASES cố định.
JOB_ROLE_RE = re.compile(
    r"(?:tuyển dụng|cần tuyển|tuyển|chiêu mộ)\s+(?:\d+\s+|vài\s+|một\s+|hai\s+|ba\s+)?"
    r"(?:giáo viên|giảng viên|nhân viên|nhân sự|lao động|kỹ sư|chuyên viên|viên chức|giáo vụ)",
    re.IGNORECASE,
)

# Cụm chỉ có trong tin **tường thuật** (thị trường, hội nghị, án, phân tích) —
# thấy là loại, kể cả khi tiêu đề có "tuyển dụng".
JOB_NEWS_PHRASES = (
    "nhu cầu", "thị trường", "đối thoại", "tư vấn", "giải quyết việc làm",
    "khảo sát", "sôi động", "sôi nổi", "khởi sắc", "kết nối việc làm",
    "ngày hội việc làm", "sàn giao dịch", "cơ hội việc làm", "thực trạng",
    "nhìn lại", "bài học", "bài toán", "biên chế", "quy định", "hướng dẫn",
    "chính sách", "lừa đảo", "hối lộ", "khởi kiện", "án phạt",
    "bảo hiểm thất nghiệp", "xuất khẩu lao động", "kiểm kê", "đề thi",
    "được quyền", "vì sao", "dự kiến", "tăng cường", "tăng cao",
    "biến mất", "tạo việc làm", "tăng tốc", "thuê giáo viên", "đua",
    # Tin **thị trường lao động** (tổng hợp, không phải một tin mời nộp hồ sơ):
    # chủ ngữ là "các/nhiều doanh nghiệp", động từ là "tăng/giảm tuyển dụng",
    # kèm con số tổng của cả tỉnh. Ghim chúng lên bản đồ sẽ đặt một "việc làm"
    # vào giữa Biên Hòa trong khi bài báo không có vị trí nào để ứng tuyển (§26).
    "các doanh nghiệp", "nhiều doanh nghiệp", "doanh nghiệp trên địa bàn",
    "trên địa bàn", "tăng tuyển dụng", "giảm tuyển dụng",
    "tuyển dụng tăng", "nhu cầu tuyển", "nhu cầu lao động",
    "cần khoảng", "thiếu hụt", "thiếu lao động", "sau lễ", "sau tết",
    "bức tranh", "điểm sáng", "dự báo", "xu hướng",
)

COMPETITION_AWARD_PHRASES = (
    "đoạt giải", "giành giải", "trao giải", "vinh danh", "đạt giải",
    "giải nhất", "giải nhì", "giải ba", "giải tư", "huy chương",
    "vô địch", "quán quân", "chung kết", "lộ diện", "chân dung", "gặp gỡ",
    "thắng kiện", "xuất sắc", "thí sinh", "công bố", "hé lộ", "dấu ấn",
    "tôn vinh", "toàn cảnh", "nhìn lại", "vì sao", "hành trình", "câu hỏi",
    "đề thi", "nữ sinh", "nam sinh", "cô giáo", "cô gái", "chàng trai",
    "giáo sư", "nữ tiến sĩ", "ca sĩ", "siêu mẫu", "đường lên đỉnh", "đội thi",
    # Tin **tường thuật/tổng kết** một cuộc thi đã chạy, không phải tin mời dự thi.
    "tuần thi", "tổng kết", "kết quả", "bế mạc", "trao thưởng",
    # Tường thuật ngày hội: "Hơn 2.000 học sinh, sinh viên tranh tài tại Ngày hội
    # Sáng tạo trẻ 2026" — mô tả cuộc thi đã diễn ra, không mời đăng ký.
    # "tranh tài" là động từ **tường thuật** ("2.000 học sinh tranh tài tại …"),
    # không phải lời mời đăng ký; "bổ ích"/"hấp dẫn" cũng chỉ có trong bài review.
    "tranh tài", "ngày hội sáng tạo", "bổ ích", "hấp dẫn",
    # Cuộc thi mỹ thuật/ẩm thực/văn nghệ vẫn lọt qua "phát động" — chặn ở đây
    # thay vì phải liệt kê từng môn (COMPETITION_NON_EDU_PHRASES chỉ loại từ
    # khoá môn học, "vẽ tranh"/"nấu ăn" ở dạng "cuộc thi vẽ tranh …").
    "vẽ tranh", "nấu ăn", "hội họa", "văn nghệ", "thời trang",
    # Sáng tác văn học/nghệ thuật và thi lý luận chính trị: cuộc thi của người
    # lớn/ngành, học sinh không có gì để đăng ký học (§26).
    "sáng tác", "văn học", "lý luận chính trị",
)

# "50 đội tham gia Cuộc thi …", "2.000 học sinh tranh tài tại …": con số + động từ
# tham gia là dấu hiệu **bài tường thuật** một cuộc thi đã chạy, không phải lời
# mời đăng ký. Bắt theo mẫu thay vì liệt kê từng cụm.
COMPETITION_REPORT_RE = re.compile(
    r"\d[\d.,]*\s*(?:đội|thí sinh|học sinh|sinh viên|bài thi|tác phẩm|trường)\s+"
    r"(?:tham gia|tranh tài|dự thi|góp mặt)",
    re.IGNORECASE,
)

# "Cuộc thi trực tuyến" trong văn bản hành chính VN gần như luôn là **thi trắc
# nghiệm tìm hiểu** (pháp luật, nghị quyết, công vụ, tiêu chuẩn hóa…): không có
# sản phẩm/dự án nào để học sinh tham gia, và mỗi xã phường đăng lại cùng một
# cuộc thi nên bản đồ ngập 6 ghim trùng nội dung (§26). Chỉ giữ khi tiêu đề nêu
# rõ một cuộc thi kỹ thuật (hackathon, lập trình, robotics…) — xem `tech_strong`.
COMPETITION_QUIZ_PHRASES = (
    "cuộc thi trực tuyến", "thi trực tuyến", "tìm hiểu pháp luật",
    "tìm hiểu nghị quyết", "nghị quyết", "công vụ", "kỹ năng số",
    "công dân số", "tiêu chuẩn hóa", "năng suất chất lượng",
    "đối ngoại nhân dân", "vươn mình", "tìm hiểu về",
)

# Tiêu đề nêu đúng một cuộc thi kỹ thuật → không áp `COMPETITION_QUIZ_PHRASES`
# (một hackathon trực tuyến vẫn là cơ hội thật).
COMPETITION_TECH_STRONG = (
    "hackathon", "lập trình", "robotics", "robot", "stem",
    "trí tuệ nhân tạo", "data science", "khoa học kỹ thuật",
)

# Địa danh thuộc "Thành phố Đồng Nai" (Đồng Nai + Bình Dương + Bà Rịa–Vũng Tàu).
#
# Chỉ dùng dạng CÓ DẤU: bản không dấu gây nhận nhầm hàng loạt ("di an" khớp cả
# "đi ăn", "dat do" khớp cả "đạt độ"). Bỏ một tin không neo được vẫn tốt hơn ghim
# sai chỗ (§26).
#
# Sắp từ cụ thể → chung: hàm trả match ĐẦU TIÊN nên "Biên Hòa" thắng "Đồng Nai".
PROVINCE_NAMES = ("Đồng Nai", "Bình Dương", "Bà Rịa - Vũng Tàu")

PROVINCE_DISTRICTS = (
    ("Biên Hòa", (r"biên hòa", r"biên hoà")),
    ("Long Khánh", (r"long khánh",)),
    ("Long Thành", (r"long thành",)),
    ("Nhơn Trạch", (r"nhơn trạch",)),
    ("Trảng Bom", (r"trảng bom",)),
    ("Xuân Lộc", (r"xuân lộc",)),
    ("Vĩnh Cửu", (r"vĩnh cửu",)),
    ("Định Quán", (r"định quán",)),
    ("Tân Phú", (r"tân phú",)),
    ("Cẩm Mỹ", (r"cẩm mỹ",)),
    ("Thống Nhất", (r"thống nhất",)),
    ("Thủ Dầu Một", (r"thủ dầu một",)),
    ("Dĩ An", (r"dĩ an",)),
    ("Thuận An", (r"thuận an",)),
    ("Bến Cát", (r"bến cát",)),
    ("Tân Uyên", (r"tân uyên",)),
    ("Bàu Bàng", (r"bàu bàng",)),
    ("Dầu Tiếng", (r"dầu tiếng",)),
    ("Phú Giáo", (r"phú giáo",)),
    ("Vũng Tàu", (r"vũng tàu",)),
    ("Bà Rịa", (r"bà rịa",)),
    ("Phú Mỹ", (r"phú mỹ",)),
    ("Long Điền", (r"long điền",)),
    ("Đất Đỏ", (r"đất đỏ",)),
    ("Xuyên Mộc", (r"xuyên mộc",)),
    ("Châu Đức", (r"châu đức",)),
    ("Côn Đảo", (r"côn đảo",)),
)

# Cụm chứa tên trùng nhưng KHÔNG thuộc tỉnh (Phú Mỹ Hưng là khu đô thị TP.HCM).
PLACE_EXCLUSIONS = (
    re.compile(r"phú\s+mỹ\s+hưng", re.IGNORECASE),
)

# Tỉnh/thành khác: nếu bài chỉ nhắc tới những nơi này thì địa danh cấp
# huyện/xã trùng tên (quận Tân Phú, Phú Mỹ…) không được coi là trong tỉnh.
COMPETING_PROVINCE_RE = re.compile(
    r"(?:hồ chí minh|tp\.?\s*hcm|sài gòn|hà nội|đà nẵng|cần thơ|hải phòng"
    r"|nghệ an|thanh hóa|quảng ninh|bắc ninh|hưng yên|thái bình|quảng ngãi)",
    re.IGNORECASE,
)

_WORD_RE = re.compile(r"[^\W\d_]+", re.UNICODE)


def _place_regex(needles) -> "re.Pattern[str]":
    # \b của Python hiểu chữ có dấu, nhưng "Phú Mỹ" vẫn khớp đầu "Phú Mỹ Hưng"
    # → các cụm rủi ro đã nằm trong PLACE_EXCLUSIONS.
    return re.compile(r"\b(?:" + "|".join(needles) + r")\b", re.IGNORECASE)


_DISTRICT_PATTERNS = tuple((name, _place_regex(needles)) for name, needles in PROVINCE_DISTRICTS)
_PROVINCE_PATTERNS = tuple((name, _place_regex((re.escape(name),))) for name in PROVINCE_NAMES)

# "Quận" chỉ tồn tại ở TP.HCM (tỉnh dùng huyện / thành phố / thị xã / phường / xã)
# nên "quận Tân Phú" là bằng chứng chống lại việc neo vào tỉnh.
_URBAN_PREFIX_RE = re.compile(r"(?:^|\W)(?:quận|q\.)\s*$", re.IGNORECASE)


def _has_urban_prefix(text: str, start: int) -> bool:
    return bool(_URBAN_PREFIX_RE.search(text[:start]))


def province_place(text: str) -> Optional[str]:
    """Tên địa danh thuộc Thành phố Đồng Nai được nhắc trong *text* (None nếu không).

    Chỉ trả về khi bằng chứng đủ chắc: địa danh cấp huyện/xã phải đi kèm tên
    tỉnh, hoặc bài không nhắc tỉnh/thành nào khác — tránh neo tin TP.HCM/Hà Nội
    vào huyện trùng tên trong tỉnh.
    """
    raw = text or ""
    for pattern in PLACE_EXCLUSIONS:
        raw = pattern.sub(" ", raw)
    if not raw.strip():
        return None

    low = raw.lower()
    province_stated = any(p.search(raw) for _, p in _PROVINCE_PATTERNS)
    competing = bool(COMPETING_PROVINCE_RE.search(raw)) and not province_stated

    if not competing:
        # Tên tỉnh viết đầy đủ ("Bà Rịa - Vũng Tàu") thắng các thành phố thành
        # phần ("Vũng Tàu", "Bà Rịa") — nếu không ghim sẽ lệch khỏi tâm tỉnh.
        for name in PROVINCE_NAMES:
            if "-" in name and re.search(_place_regex((re.escape(name),)), raw):
                return name

        for name, pattern in _DISTRICT_PATTERNS:
            m = pattern.search(raw)
            if not m:
                continue
            # "Thống Nhất" trùng cụm thường "thống nhất" (phương án thống nhất…)
            # → chỉ nhận khi viết hoa đúng tên riêng.
            if name == "Thống Nhất" and "Thống Nhất" not in raw and "THỐNG NHẤT" not in raw:
                continue
            if _has_urban_prefix(low, m.start()):
                continue
            return name

    for name, pattern in _PROVINCE_PATTERNS:
        if pattern.search(raw):
            return name
    return None

_WS_RE = re.compile(r"\s+")
_TAG_RE = re.compile(r"<[^>]+>")
_PUBDATE_FORMATS = (
    "%a, %d %b %Y %H:%M:%S %z",
    "%a, %d %b %Y %H:%M:%S",
    "%Y-%m-%dT%H:%M:%S%z",
    "%Y-%m-%dT%H:%M:%SZ",
    "%Y-%m-%d %H:%M:%S",
    "%Y-%m-%d",
)


def parse_published(raw: Optional[str]) -> Optional[datetime]:
    """Parse an RSS/Atom date into an aware UTC datetime (``None`` when absent)."""
    if not raw:
        return None
    raw = raw.strip()
    try:
        dt = email.utils.parsedate_to_datetime(raw)
        if dt is not None:
            return dt.astimezone(timezone.utc) if dt.tzinfo else dt.replace(tzinfo=timezone.utc)
    except (TypeError, ValueError, IndexError):
        pass
    for fmt in _PUBDATE_FORMATS:
        try:
            dt = datetime.strptime(raw, fmt)
            return dt.astimezone(timezone.utc) if dt.tzinfo else dt.replace(tzinfo=timezone.utc)
        except ValueError:
            continue
    return None


def strip_html(fragment: str) -> str:
    """Turn an RSS description fragment into plain text (Vietnamese preserved)."""
    if not fragment:
        return ""
    text = re.sub(r"<(script|style)[^>]*>.*?</\1>", " ", fragment, flags=re.IGNORECASE | re.DOTALL)
    text = re.sub(r"<br\s*/?>|</p>", "\n", text, flags=re.IGNORECASE)
    text = _TAG_RE.sub(" ", text)
    text = _html.unescape(text)
    if "&" in text:
        text = _html.unescape(text)
    text = re.sub(r"[ \t\u00a0]+", " ", text)
    text = re.sub(r"\n{3,}", "\n\n", text)
    return text.strip()


def _localname(tag: str) -> str:
    return tag.rsplit("}", 1)[-1].lower() if "}" in tag else tag.lower()


def _child_text(node: ET.Element, *names: str) -> Optional[str]:
    wanted = {n.lower() for n in names}
    for child in node:
        if _localname(child.tag) in wanted:
            return (child.text or "").strip() or None
    return None


def _entry_link(node: ET.Element) -> Optional[str]:
    for child in node:
        if _localname(child.tag) != "link":
            continue
        href = child.attrib.get("href")
        if href:
            return href.strip()
        if child.text and child.text.strip().startswith("http"):
            return child.text.strip()
    return _child_text(node, "guid", "id", "origlink")


def _entry_images(node: ET.Element, description_html: str) -> List[str]:
    cands: List[str] = []
    for child in node:
        name = _localname(child.tag)
        if name in ("thumb", "image", "thumbnail"):
            if child.text:
                cands.append(child.text.strip())
        elif name in ("content", "enclosure"):
            url = child.attrib.get("url")
            if url:
                cands.append(url)
    imgs = pick_image_urls(cands, limit=3)
    if imgs:
        return imgs
    return image_from_html(description_html, limit=3)


def parse_feed(xml_text: str, source_id: str, source_name: str) -> List[Dict[str, Any]]:
    """Parse an RSS 2.0 or Atom feed into normalised article dicts.

    Returns ``[]`` (never raises) when the document is not valid XML — feeds
    change shape without warning and the crawler must degrade, not crash.
    """
    if not xml_text:
        return []
    try:
        root = ET.fromstring(xml_text.encode("utf-8") if isinstance(xml_text, str) else xml_text)
    except ET.ParseError:
        return []
    except Exception:
        return []

    items: List[Dict[str, Any]] = []
    for node in root.iter():
        name = _localname(node.tag)
        if name not in ("item", "entry"):
            continue
        title = _child_text(node, "title") or ""
        title = strip_html(title)
        if len(title) < 8:
            continue
        link = _entry_link(node) or ""
        if not link.startswith("http"):
            continue
        desc_html = _child_text(node, "description", "summary", "content", "encoded") or ""
        body = strip_html(desc_html)
        images = _entry_images(node, desc_html)
        published = parse_published(
            _child_text(node, "pubdate", "published", "updated", "date", "dc:date")
        )
        category = _child_text(node, "category") or ""
        items.append({
            "title": _WS_RE.sub(" ", title)[:255],
            "url": link,
            "summary": body[:1200],
            "images": images,
            "published_at": published,
            "source_id": source_id,
            "source_name": source_name,
            "category": strip_html(category)[:100],
        })
    return items


_TITLE_SUFFIX_RE = re.compile(r"\s+[-–—|]\s+[^-–—|]{2,60}$")
_TITLE_NOISE_RE = re.compile(r"[^\w\s]", re.UNICODE)
# Tên cuộc thi trong ngoặc kép — phần ổn định nhất của tiêu đề.
_QUOTED_RE = re.compile(r"[\"“”„«»'‘’]([^\"“”„«»'‘’]{15,120})[\"“”„«»'‘’]")


def competition_key(title: str) -> str:
    """Collapse the same competition republished by several outlets into one key.

    Google News lists the same announcement once per publisher ("… - Báo Đồng
    Nai", "… - UBND phường Tân Phú"), and every ward reposts the provincial
    notice verbatim. Keying pins by URL therefore drew 6 identical pins a few
    hundred metres apart (§26). The key drops the trailing " - <publisher>",
    punctuation and emoji, then collapses whitespace.
    """
    text = (title or "").strip()
    # Nhiều bản lặp đăng kèm 2 hậu tố ("… - Báo Đồng Nai - 09/12"): bóc hai lần.
    for _ in range(2):
        stripped = _TITLE_SUFFIX_RE.sub("", text).strip()
        if stripped and len(stripped) >= 20:
            text = stripped
    text = _TITLE_NOISE_RE.sub(" ", text.lower())
    text = re.sub(r"\s+", " ", text).strip()
    # Nếu có tên trong ngoặc kép thì dùng nó: "Đồng Nai tổ chức Cuộc thi trực
    # tuyến “X”" và "PHÁT ĐỘNG CUỘC THI TRỰC TUYẾN “X”" là cùng một cuộc thi.
    quoted = _QUOTED_RE.search(text)
    if quoted:
        return quoted.group(1).strip()
    return text


_TITLE_PREFIX_RE = re.compile(r"^\s*(?:\[[^\]]{1,30}\]|[^\w\s]{1,6})\s*", re.UNICODE)


def competition_title(title: str) -> str:
    """Display title for a competition pin: no publisher suffix, no emoji/noise.

    Stored in `hackathons.title`, which is the unique key the crawler upserts on
    — so the same announcement from six ward pages collapses into one row (§26).
    """
    text = competition_key(title)
    # Giữ lại chữ hoa gốc: chỉ bóc hậu tố/tiền tố trên chuỗi đã chuẩn hoá.
    original = (title or "").strip()
    for _ in range(2):
        stripped = _TITLE_SUFFIX_RE.sub("", original).strip()
        if stripped and len(stripped) >= 20:
            original = stripped
    for _ in range(2):
        cleaned = _TITLE_PREFIX_RE.sub("", original).strip()
        if cleaned:
            original = cleaned
    original = re.sub(r"\s+", " ", original).strip()
    return (original or text)[:255]


def classify(title: str, summary: str = "") -> Optional[str]:
    """Map a headline (+ summary) to the feature bucket it belongs to.

    Matching is **title-first**: a summary mentions many things (a school event,
    a policy, a sponsor) so matching on it alone would file ordinary news as a
    scholarship/competition. The only summary-level signal accepted is the
    literal phrase "học bổng".

    `job` and `competition` are stricter than keyword matching, because a news
    article *about* the labour market or an award ceremony contains the same
    keywords as a real offer:

    * `job` needs an offer phrase ("thông báo tuyển dụng", "cần tuyển", …) and
      no news phrase ("thị trường", "nhu cầu", "đối thoại", …). Google News
      returns many market reports; pinning those would put a "việc làm" pin on
      an article that has no vacancy at all (§26).
    * `competition` needs a call phrase ("phát động", "khởi động", …) and no
      award phrase ("đoạt giải", "trao giải", …). Two tiers: a headline that
      names a place inside the province only needs a competition noun + a
      "đang diễn ra" signal (the pin lands on the map, so local news is worth
      keeping); a nationwide headline is kept only when the subject is a
      technology/academic competition, because it cannot be pinned anyway.

    Order matters: a scholarship headline often mentions the awarding
    competition, so scholarships are checked first.
    """
    head = (title or "").lower()
    body = (summary or "").lower()
    if not head and not body:
        return None
    if any(k in head for k in SCHOLARSHIP_KEYWORDS) or "học bổng" in body:
        return "scholarship"
    # Concrete buckets are resolved first. A headline like "cần tuyển giảng viên
    # công nghệ thông tin" or "toạ đàm giáo dục STEM" also contains competition
    # keywords ("công nghệ", "stem"); if competition ran first it would pre-empt
    # them with `return None`. Competition is the fallback for tech/academic
    # headlines that do not belong to any other bucket.
    if any(k in head for k in SPONSORSHIP_KEYWORDS):
        return "sponsorship"
    if any(k in head for k in INTERNSHIP_KEYWORDS):
        return "internship"
    if any(k in head for k in JOB_KEYWORDS):
        # Market reports / policy pieces carry the keyword but no vacancy.
        if any(k in head for k in JOB_NEWS_PHRASES):
            return None
        if any(k in head for k in JOB_OFFER_PHRASES) or JOB_ROLE_RE.search(head):
            return "job"
        return None
    if any(k in head for k in EVENT_KEYWORDS):
        return "event"
    return _classify_competition(head, title or "")


def _classify_competition(head: str, title: str) -> Optional[str]:
    competition_kw = any(k in head for k in COMPETITION_KEYWORDS) or bool(
        COMPETITION_AI_RE.search(head)
    )
    # Cuộc thi địa phương là điểm ghim hợp lệ ngay cả khi tiêu đề không nêu
    # công nghệ — học sinh trong tỉnh vẫn cần thấy "Hội thi … cấp tỉnh".
    local_place = province_place(title)
    if comp_terms := (competition_kw or local_place):
        tech_strong = any(k in head for k in COMPETITION_TECH_STRONG)
        blocked = (
            any(k in head for k in COMPETITION_AWARD_PHRASES)
            # Thi hát / thi ảnh / thiết kế Giáng sinh / viết thư UPU… không phải
            # cuộc thi của bản đồ giáo dục.
            or any(k in head for k in COMPETITION_NON_EDU_PHRASES)
            # Thi trắc nghiệm tìm hiểu pháp luật/nghị quyết/công vụ (§26).
            or (any(k in head for k in COMPETITION_QUIZ_PHRASES) and not tech_strong)
            # "50 đội tham gia …" — tường thuật, không phải mời đăng ký.
            or (bool(COMPETITION_REPORT_RE.search(head)) and not tech_strong)
        )
        # Phải có danh từ cuộc thi: "khởi động dự án xây trường" có call phrase
        # nhưng không phải cuộc thi.
        if not blocked and any(k in head for k in COMPETITION_NOUNS):
            if local_place and any(k in head for k in COMPETITION_LOCAL_SIGNALS):
                return "competition"
            if competition_kw and any(k in head for k in COMPETITION_CALL_PHRASES):
                return "competition"
        # Competition keyword but not an open contest → coverage, not a pin.
        if comp_terms:
            return None
    return None


def matched_keywords(text: str) -> List[str]:
    low = (text or "").lower()
    hits = []
    for group in (SCHOLARSHIP_KEYWORDS, COMPETITION_KEYWORDS, SPONSORSHIP_KEYWORDS,
                  INTERNSHIP_KEYWORDS, JOB_KEYWORDS, EVENT_KEYWORDS):
        for kw in group:
            if kw in low and kw not in hits:
                hits.append(kw)
    return hits[:6]