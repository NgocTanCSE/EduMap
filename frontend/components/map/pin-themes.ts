import { GraduationCap, BookOpen, Atom, Leaf, ShoppingCart, Heart, Wifi, Coffee, UtensilsCrossed, Store, MapPin, Shield, Target, Construction, Briefcase, Trophy, CloudRain, type LucideIcon, } from "lucide-react";
// §44: legend dẫn xuất từ PIN_THEMES — chỉ một nguồn icon/màu cho ghim và chú giải.
export type PinShape = "poi" | "featured" | "analysis";
export type PinSize = "sm" | "md" | "lg";
export type BadgeType = "verified" | "new" | "progress" | "amount" | "none";
export interface PinBadge {
    type: BadgeType;
    value?: number | string;
}
export interface PinThemeDef {
    color: string;
    icon: LucideIcon;
    shape: PinShape;
    size: PinSize;
    badgeSlot?: boolean;
}
export const PIN_THEMES: Record<string, PinThemeDef> = {
    stem: { color: "text-destructive", icon: Atom, shape: "featured", size: "md", badgeSlot: true },
    green: { color: "text-green-600", icon: Leaf, shape: "featured", size: "md", badgeSlot: true },
    summer: { color: "text-orange-500", icon: GraduationCap, shape: "featured", size: "md", badgeSlot: true },
    wifi: { color: "text-amber-400", icon: Wifi, shape: "featured", size: "md", badgeSlot: true },
    market: { color: "text-primary", icon: ShoppingCart, shape: "featured", size: "md", badgeSlot: true },
    donate: { color: "text-red-500", icon: Heart, shape: "featured", size: "md", badgeSlot: true },
    job: { color: "text-teal-600", icon: Briefcase, shape: "featured", size: "md", badgeSlot: true },
    hackathon: { color: "text-violet-500", icon: Trophy, shape: "featured", size: "md", badgeSlot: true },
    // Hai lớp phân tích vẽ bằng overlay riêng (không phải POI), dùng cho dòng
    // "Lớp ghim" trên `/map` — trước đây khai riêng trong `LAYER_ICONS`.
    climate: { color: "text-destructive", icon: CloudRain, shape: "analysis", size: "md" },
    "learning-space": { color: "text-accent", icon: BookOpen, shape: "analysis", size: "md" },
    // Mỗi loại một icon + màu riêng — trước đây cafe/restaurant cùng HomeIcon và
    // library/lab/market cùng text-primary nên ghim trông lộn xộn (§44).
    university: { color: "text-accent", icon: GraduationCap, shape: "poi", size: "md" },
    school: { color: "text-accent", icon: GraduationCap, shape: "poi", size: "md" },
    // "Cơ sở giáo dục" là lớp gộp của trường/đại học; dòng "Lớp ghim" tra khoá
    // này nên phải có theme riêng, nếu không sẽ rơi về ghim xám `_default`.
    poi: { color: "text-accent", icon: GraduationCap, shape: "poi", size: "md" },
    library: { color: "text-primary", icon: BookOpen, shape: "poi", size: "md" },
    bookstore: { color: "text-destructive", icon: BookOpen, shape: "poi", size: "md" },
    lab: { color: "text-purple-500", icon: Atom, shape: "poi", size: "md" },
    stem_poi: { color: "text-purple-500", icon: Atom, shape: "poi", size: "md" },
    green_poi: { color: "text-green-600", icon: Leaf, shape: "poi", size: "md" },
    park: { color: "text-green-600", icon: Leaf, shape: "poi", size: "md" },
    cafe: { color: "text-orange-500", icon: Coffee, shape: "poi", size: "md" },
    restaurant: { color: "text-rose-500", icon: UtensilsCrossed, shape: "poi", size: "md" },
    market_poi: { color: "text-teal-600", icon: ShoppingCart, shape: "poi", size: "md" },
    convenience: { color: "text-indigo-500", icon: Store, shape: "poi", size: "md" },
    survey: { color: "text-purple-500", icon: Target, shape: "analysis", size: "md", badgeSlot: true },
    route_origin: { color: "text-blue-500", icon: MapPin, shape: "analysis", size: "md" },
    route_dest: { color: "text-red-500", icon: MapPin, shape: "analysis", size: "md" },
    hazard: { color: "text-destructive", icon: Shield, shape: "analysis", size: "md", badgeSlot: true },
    gap: { color: "text-muted-foreground", icon: Construction, shape: "analysis", size: "md" },
    _default: { color: "text-muted-foreground", icon: MapPin, shape: "poi", size: "md" },
};
export function getPinTheme(category: string): PinThemeDef {
    const key = (category || "_default").toLowerCase();
    return PIN_THEMES[key] || PIN_THEMES["_default"];
}
export interface PinLegendItem {
    category: string;
    label: string;
    icon: LucideIcon;
    color: string;
    shape: PinShape;
}
function legendItem(category: string, label: string, themeKey?: string): PinLegendItem {
    const t = getPinTheme(themeKey || category);
    return { category, label, icon: t.icon, color: t.color, shape: t.shape };
}
// Chỉ khai nhãn tiếng Việt + thứ tự; icon/màu/shape lấy từ PIN_THEMES (§44).
export const PIN_LEGEND: PinLegendItem[] = [
    legendItem("stem", "Phòng thí nghiệm STEM"),
    legendItem("green", "Thử thách sống xanh"),
    legendItem("summer", "Chiến dịch mùa hè"),
    legendItem("wifi", "Trạm Wifi"),
    legendItem("donate", "Quyên góp"),
    legendItem("market", "Chợ & trao đổi"),
    legendItem("job", "Việc làm"),
    legendItem("hackathon", "Hackathon / Cuộc thi"),
];
export const POI_LEGEND: PinLegendItem[] = [
    legendItem("university", "Đại học / Cao đẳng"),
    legendItem("school", "Trường học"),
    legendItem("library", "Thư viện"),
    legendItem("bookstore", "Nhà sách"),
    legendItem("lab", "Phòng Lab"),
    // "green"/"market" xuất hiện ở cả 2 mục: lớp ghim chức năng (ngôi sao) và
    // loại địa điểm (giọt nước). Dùng khoá alias để mỗi mục giữ đúng hình/màu
    // riêng thay vì kéo theo hình của lớp featured.
    legendItem("green", "Không gian xanh", "green_poi"),
    legendItem("cafe", "Quán cà phê / Nơi học"),
    legendItem("restaurant", "Nhà hàng"),
    legendItem("market", "Chợ / Siêu thị", "market_poi"),
    legendItem("convenience", "Cửa hàng tiện lợi"),
];
export const ANALYSIS_LEGEND: PinLegendItem[] = [
    legendItem("survey", "Điểm khảo sát"),
    legendItem("route_origin", "Điểm xuất phát"),
    legendItem("route_dest", "Điểm đến"),
    legendItem("hazard", "Vùng nguy hiểm"),
    legendItem("gap", "Khoảng trống"),
];
