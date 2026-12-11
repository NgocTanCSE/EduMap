# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""
eval_news_classifier.py — measured accuracy of crawlers/news_sources.classify.

The classifier decides which feature bucket a news headline belongs to
(scholarship / competition / sponsorship / internship / job / event / none).
Getting this wrong pins the wrong content on the map, so it is the one
non-trivial heuristic in the crawler worth a confusion matrix.

Run:
    python3 scripts/eval/eval_news_classifier.py

Output: per-class precision/recall/F1, overall accuracy and a confusion matrix,
printed as text and written to scripts/eval/results/news_classifier.json.
The labelled set below is hand-checked real Vietnamese headlines — extend it,
do not fabricate.
"""

from __future__ import annotations

import json
import os
import sys
from collections import Counter, defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "crawlers"))

from news_sources import classify  # noqa: E402

LABELS = ["scholarship", "competition", "sponsorship", "internship", "job", "event", "none"]

# (title, summary, expected_label). Hand-labelled from real VN education press.
CASES: list[tuple[str, str, str]] = [
    # --- scholarship -------------------------------------------------------
    ("Học bổng toàn phần du học Đức dành cho học sinh THPT", "", "scholarship"),
    ("Đại học Quốc gia Hà Nội trao học bổng cho thủ khoa", "", "scholarship"),
    ("Học bổng Vingroup 2026 nhận hồ sơ đến hết tháng 4", "", "scholarship"),
    ("Hàng nghìn suất học bổng cho sinh viên nghèo vượt khó", "", "scholarship"),
    ("Trao 200 suất học bổng cho học sinh giỏi Đồng Nai", "", "scholarship"),
    ("Cơ hội nhận học bổng thạc sĩ tại Nhật Bản", "", "scholarship"),

    # --- competition (open, local) ----------------------------------------
    ("Hội thi khoa học kỹ thuật cấp tỉnh Đồng Nai khai mạc", "", "competition"),
    ("Phát động cuộc thi sáng tạo robot dành cho học sinh Biên Hòa", "", "competition"),
    ("Khởi động cuộc thi lập trình dành cho sinh viên Đồng Nai", "", "competition"),
    ("Cuộc thi tin học trẻ tỉnh Đồng Nai bắt đầu nhận bài", "", "competition"),

    # --- competition, must be rejected (coverage / quiz / non-edu) ---------
    ("Học sinh Đồng Nai đoạt giải nhất cuộc thi quốc tế", "", "none"),
    ("Tổng kết cuộc thi sáng tạo thanh thiếu niên năm 2026", "", "none"),
    ("Hàng nghìn học sinh tranh tài tại hội khỏe Phù Đổng", "", "none"),
    ("Cuộc thi trực tuyến tìm hiểu pháp luật cho học sinh", "", "none"),
    ("Cuộc thi viết thư UPU lần thứ 55 phát động toàn quốc", "", "none"),
    ("Hội thi vẽ tranh thiếu nhi chào mừng ngày 20/11", "", "none"),

    # --- job (real vacancy) ------------------------------------------------
    ("Trường THPT Nguyễn Trãi tuyển dụng 5 giáo viên", "", "job"),
    ("Thông báo tuyển dụng viên chức ngành giáo dục Đồng Nai 2026", "", "job"),
    ("Trường Đại học Lạc Hồng cần tuyển giảng viên công nghệ thông tin", "", "job"),

    # --- job, must be rejected (market reports) ----------------------------
    ("Các doanh nghiệp tại Đồng Nai tăng tuyển dụng lao động", "", "none"),
    ("Nhiều doanh nghiệp ở Bình Dương tiếp tục tuyển dụng sau lễ", "", "none"),
    ("Dự báo xu hướng tuyển dụng ngành công nghệ năm 2027", "", "none"),
    ("Nhu cầu tuyển dụng lao động tăng mạnh trong quý I", "", "none"),

    # --- internship --------------------------------------------------------
    ("FPT Software nhận thực tập sinh kỳ hè 2026", "", "internship"),
    ("Chương trình thực tập sinh tại VNG Corporation mở đơn", "", "internship"),

    # --- event -------------------------------------------------------------
    ("Hội thảo hướng nghiệp cho học sinh lớp 12 tại Đồng Nai", "", "event"),
    ("Ngày hội tuyển sinh đại học 2026 diễn ra tại Biên Hòa", "", "event"),
    ("Toạ đàm giáo dục STEM cùng chuyên gia quốc tế", "", "event"),

    # --- sponsorship -------------------------------------------------------
    ("Doanh nghiệp tài trợ 5 tỷ đồng xây thư viện cho trường nghèo", "", "sponsorship"),

    # --- none (plain school news) -----------------------------------------
    ("Lễ khai giảng năm học mới tại Đồng Nai", "", "none"),
    ("Thủ khoa bật khóc trong lễ tốt nghiệp", "", "none"),
    ("Điểm chuẩn đại học năm 2026 chính thức công bố", "", "none"),

    # --- adversarial: keyword overlap across buckets -----------------------
    # "công nghệ" is a competition keyword but these are job/seminar/policy.
    ("Tuyển dụng 5 giáo viên tin học cho trường THPT", "", "job"),
    ("Thông báo tuyển dụng giảng viên khoa công nghệ thông tin", "", "job"),
    ("Hội thảo công nghệ giáo dục dành cho hiệu trưởng", "", "event"),
    ("Tọa đàm STEM và hướng nghiệp tại Đồng Nai", "", "event"),
    ("Bộ GD&ĐT ban hành chính sách mới về tuyển dụng giáo viên", "", "none"),
    ("Trường đại học công bố đề án tuyển sinh năm 2026", "", "none"),
    # "khuyến học" / "quỹ" without "học bổng" is sponsorship-ish, not scholarship
    ("Quỹ khuyến học trao thưởng học sinh giỏi", "", "none"),
    # Hackathon rolling call is a real competition
    ("Hackathon sinh viên 2026 mở đăng ký tham gia", "", "competition"),
    # A "cuộc thi" that is an award recap, not open
    ("Lễ trao giải cuộc thi khoa học kỹ thuật cấp quốc gia", "", "none"),
    # Internship vs job boundary
    ("Công ty công nghệ tuyển thực tập sinh phân tích dữ liệu", "", "internship"),
    # Scholarship inside a summary only via literal phrase
    ("Tin giáo dục trong ngày", "Nhiều trường công bố học bổng cho tân sinh viên", "scholarship"),
]


def evaluate(cases: list[tuple[str, str, str]]) -> dict:
    confusion: dict[str, Counter] = defaultdict(Counter)
    correct = 0
    rows = []
    for title, summary, expected in cases:
        predicted = classify(title, summary) or "none"
        confusion[expected][predicted] += 1
        ok = predicted == expected
        correct += int(ok)
        rows.append({"title": title, "expected": expected, "predicted": predicted, "ok": ok})

    per_class = {}
    for label in LABELS:
        tp = confusion[label][label]
        fn = sum(v for k, v in confusion[label].items() if k != label)
        fp = sum(confusion[other][label] for other in LABELS if other != label)
        precision = tp / (tp + fp) if (tp + fp) else 0.0
        recall = tp / (tp + fn) if (tp + fn) else 0.0
        f1 = 2 * precision * recall / (precision + recall) if (precision + recall) else 0.0
        per_class[label] = {
            "support": tp + fn,
            "tp": tp,
            "fp": fp,
            "fn": fn,
            "precision": round(precision, 3),
            "recall": round(recall, 3),
            "f1": round(f1, 3),
        }

    total = len(cases)
    return {
        "total": total,
        "correct": correct,
        "accuracy": round(correct / total, 3) if total else 0.0,
        "per_class": per_class,
        "confusion": {label: dict(confusion[label]) for label in LABELS},
        "rows": rows,
    }


def render(report: dict) -> str:
    lines = []
    lines.append(f"Accuracy: {report['correct']}/{report['total']} = {report['accuracy'] * 100:.1f}%")
    lines.append("")
    lines.append(f"{'class':<14}{'support':>8}{'prec':>8}{'recall':>8}{'f1':>8}")
    for label in LABELS:
        m = report["per_class"][label]
        if m["support"] == 0 and m["fp"] == 0:
            continue
        lines.append(
            f"{label:<14}{m['support']:>8}{m['precision']:>8.3f}{m['recall']:>8.3f}{m['f1']:>8.3f}"
        )
    lines.append("")
    lines.append("Misclassified rows:")
    misses = [r for r in report["rows"] if not r["ok"]]
    if not misses:
        lines.append("  (none)")
    for row in misses:
        lines.append(f"  expected={row['expected']:<12} predicted={row['predicted']:<12} {row['title']}")
    return "\n".join(lines)


def main() -> int:
    report = evaluate(CASES)
    print(render(report))
    out_dir = os.path.join(ROOT, "scripts", "eval", "results")
    os.makedirs(out_dir, exist_ok=True)
    out_path = os.path.join(out_dir, "news_classifier.json")
    with open(out_path, "w", encoding="utf-8") as fh:
        json.dump(report, fh, ensure_ascii=False, indent=2)
    print(f"\nWrote {out_path}")
    return 0 if report["accuracy"] >= 0.85 else 1


if __name__ == "__main__":
    sys.exit(main())
