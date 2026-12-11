// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import type { Metadata } from "next";
import type { ReactNode } from "react";
import Link from "next/link";
import ContentShell from "@/components/ui/ContentShell";

export const metadata: Metadata = {
  title: "Chính sách quyền riêng tư — EduMap",
  description:
    "EduMap lưu dữ liệu gì, vì sao, và cách bạn yêu cầu xoá dữ liệu cá nhân.",
};

const SECTIONS: Array<{ heading: string; body: ReactNode }> = [
  {
    heading: "1. Dữ liệu chúng tôi lưu",
    body: (
      <ul className="list-disc space-y-1 pl-5">
        <li>Tài khoản: email, họ tên, mật khẩu (băm bằng argon2id, không lưu dạng thô).</li>
        <li>Tuỳ chọn hồ sơ: ảnh đại diện, số điện thoại, ngày sinh, chuyên ngành, giới thiệu — chỉ khi bạn tự nhập.</li>
        <li>Nội dung bạn tạo: bài viết cộng đồng, bình luận, đánh giá, lượt đóng góp, đội thi.</li>
        <li>Nhật ký kỹ thuật: địa chỉ IP và trình duyệt (user-agent) cho hành động quản trị, phục vụ kiểm toán.</li>
      </ul>
    ),
  },
  {
    heading: "2. Mục đích sử dụng",
    body: (
      <p>
        Dữ liệu chỉ dùng để vận hành EduMap: xác thực đăng nhập, hiển thị bản đồ và
        nội dung bạn tạo, chống lạm dụng, và kiểm toán thao tác quản trị. Chúng tôi
        không bán dữ liệu cá nhân cho bên thứ ba.
      </p>
    ),
  },
  {
    heading: "3. Dữ liệu bản đồ và nguồn bên thứ ba",
    body: (
      <p>
        Địa điểm trên bản đồ lấy từ các nguồn công khai (OpenStreetMap, OpenLibrary,
        tin RSS giáo dục). Mỗi bản ghi giữ link nguồn gốc và giấy phép riêng của
        nguồn đó. Bản đồ nền dùng CARTO.
      </p>
    ),
  },
  {
    heading: "4. Thời gian lưu và xoá dữ liệu",
    body: (
      <p>
        Bạn có thể xoá tài khoản bất kỳ lúc nào tại trang Hồ sơ. Khi xoá, email,
        số điện thoại, ngày sinh, ảnh đại diện và phần giới thiệu được ẩn danh
        hoá ngay lập tức, phiên đăng nhập bị thu hồi; nội dung bạn đã đăng công
        khai không gắn với danh tính của bạn nữa.
      </p>
    ),
  },
  {
    heading: "5. Quyền của bạn",
    body: (
      <ul className="list-disc space-y-1 pl-5">
        <li>Xem và chỉnh sửa hồ sơ tại trang Hồ sơ.</li>
        <li>Yêu cầu xoá dữ liệu cá nhân (nút Xoá tài khoản ở trang Hồ sơ).</li>
        <li>Liên hệ quản trị viên EduMap nếu cần hỗ trợ thêm.</li>
      </ul>
    ),
  },
];

export default function PrivacyPage() {
  return (
    <ContentShell>
      <div className="space-y-2">
        <h1 className="text-2xl font-bold sm:text-3xl">Chính sách quyền riêng tư</h1>
        <p className="text-sm text-muted-foreground/70">
          Cập nhật: 12/2026 · Tuân thủ Nghị định 13/2023/NĐ-CP về bảo vệ dữ liệu cá nhân.
        </p>
      </div>

      <div className="space-y-5">
        {SECTIONS.map((section) => (
          <section key={section.heading} className="card-surface p-5">
            <h2 className="mb-2 text-base font-semibold">{section.heading}</h2>
            <div className="text-sm leading-relaxed text-foreground/80">{section.body}</div>
          </section>
        ))}
      </div>

      <p className="text-xs text-muted-foreground/60">
        Quay lại <Link href="/auth/login" className="text-primary hover:underline">đăng nhập</Link> hoặc{" "}
        <Link href="/features" className="text-primary hover:underline">danh mục tính năng</Link>.
      </p>
    </ContentShell>
  );
}
