/**
 * Ranh giới "Thành phố Đồng Nai" (đơn vị hành chính 2025 = Đồng Nai + Bình Dương
 * + Bà Rịa–Vũng Tàu) và các tỉnh lân cận.
 *
 * Nguồn: geoBoundaries `geoBoundaries-VNM-ADM1_simplified.geojson` (CC BY 4.0,
 * https://www.geoboundaries.org/), làm tròn 4 chữ số thập phân (~11 m).
 * Sinh lại bằng `scripts/build_dongnai_geo.py`.
 *
 * Mọi trang bản đồ phải dùng các hằng ở đây — không hardcode bbox/toạ độ khác.
 */

/** Một tỉnh lân cận vẽ mờ để thấy Đồng Nai nằm ở đâu trong khu vực. */
export interface NeighborBoundary {
    type: 'FeatureCollection';
    features: Array<{
        type: 'Feature';
        properties: { name: string; isFocus: false };
        geometry: { type: string; coordinates: unknown };
    }>;
}

export interface FocusBoundary {
    type: 'FeatureCollection';
    features: Array<{
        type: 'Feature';
        properties: { name: string; isFocus: true; parts: string[] };
        geometry: { type: 'MultiPolygon'; coordinates: unknown };
    }>;
}

/** Bbox của vùng Đồng Nai mới (S, W, N, E) — dùng để giới hạn bản đồ + API. */
export const DONG_NAI_BBOX = {
    minLat: 10.3268,
    minLng: 106.3629,
    maxLat: 11.5476,
    maxLng: 107.5524,
} as const;

/** Tâm bản đồ mặc định của vùng Đồng Nai mới. */
export const DONG_NAI_CENTER: [number, number] = [10.9372, 106.9577];

/** Zoom mặc định: đủ rộng để thấy trọn vùng, đủ gần để thấy phố. */
export const DONG_NAI_DEFAULT_ZOOM = 10;

/** Padding (độ) khi fitBounds — tránh ghim sát mép khi panel mở. */
export const DONG_NAI_FIT_PADDING = 0.02;

/**
 * `[[S,W],[N,E]]` cho Leaflet `maxBounds`. Nới rộng hơn bbox một chút để người
 * dùng vẫn kéo/nudge được, nhưng không lấn sang tỉnh khác quá mức.
 */
export const DONG_NAI_MAX_BOUNDS: [[number, number], [number, number]] = [
    [DONG_NAI_BBOX.minLat - 0.12, DONG_NAI_BBOX.minLng - 0.12],
    [DONG_NAI_BBOX.maxLat + 0.12, DONG_NAI_BBOX.maxLng + 0.12],
];

/**
 * Ngưỡng phát hiện "viewport đã ra ngoài Đồng Nai": nếu tâm bản đồ (hoặc phần
 * lớn viewport) nằm ngoài bbox này thì hiện gợi ý "kéo về Đồng Nai".
 */
export function isInsideDongNai(lat: number, lng: number): boolean {
    return (
        lat >= DONG_NAI_BBOX.minLat &&
        lat <= DONG_NAI_BBOX.maxLat &&
        lng >= DONG_NAI_BBOX.minLng &&
        lng <= DONG_NAI_BBOX.maxLng
    );
}

/** Đường dẫn tới GeoJSON trong `public/geo/`. */
export const DONG_NAI_FOCUS_URL = '/geo/dong-nai-focus.json';
export const DONG_NAI_NEIGHBORS_URL = '/geo/dong-nai-neighbors.json';
