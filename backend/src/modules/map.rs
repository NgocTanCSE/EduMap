//! Map module — `/map/*` and `/map/routing/*` endpoints: POIs, locations,
//! categories, stats, routing, climate, data gaps, survey planning,
//! resource optimisation, NL search.
//!
//! All SQL uses the runtime API (`query!` requires a live DB at compile time).
//! PostGIS `ST_Intersects`/`ST_DWithin` are used directly (DB = Postgres
//! + PostGIS).

use crate::common::auth::{authenticated_user, AuthUser};
use crate::common::error::AppError;
use crate::common::response::ApiResponse;
use crate::db::pool::DbPool;
use crate::modules::proxy::{proxy_get_routing, proxy_to_ai_service};
use sqlx::Row;
use axum::extract::{Extension, Path, Query, State};
use axum::Json;
use serde::{Deserialize, Serialize};
use tracing::error;


// ---------------------------------------------------------------------------
// SQL statements
// ---------------------------------------------------------------------------

const DB_SELECT_POIS_BY_BBOX: &str = r#"
    SELECT id, name, description, type_id, address, city,
           ST_AsText(location) AS location, status, verified,
           CAST(rating_avg AS DOUBLE PRECISION) AS rating_avg, rating_count, created_at,
           to_jsonb(map_points)->>'photos'     AS photos,
           to_jsonb(map_points)->>'source_url' AS source_url
    FROM map_points
    WHERE ST_Intersects(location::geometry, ST_MakeEnvelope($1, $2, $3, $4, 4326))
    AND deleted_at IS NULL
    LIMIT 5000
"#;

/// Category-filtered `map_points`: `type_id` **or** the raw OSM type stored in
/// `description` (`school`, `wifi_park`, …).
///
/// The old filter used `LOWER(description) LIKE '%wifi%'`, which matched every
/// row whose *prose* mentions wifi (a café description "Quán/cafe có wifi — …"),
/// so `?category=wifi` returned 54 pins while the unfiltered list only mapped 19
/// to wifi (§44). Matching the exact trimmed OSM type against the same alias set
/// `os_location_category` accepts keeps both branches on the same rows.
const DB_SELECT_POIS_BY_TYPE_ID: &str = r#"
    SELECT id, name, description, type_id, address, city,
           ST_AsText(location) AS location, status, verified,
           CAST(rating_avg AS DOUBLE PRECISION) AS rating_avg, rating_count, created_at,
           to_jsonb(map_points)->>'photos'     AS photos,
           to_jsonb(map_points)->>'source_url' AS source_url
    FROM map_points
    WHERE (type_id = $1 OR LOWER(TRIM(description)) = ANY($2))
    AND deleted_at IS NULL
    LIMIT 5000
"#;

const DB_SELECT_LOCATIONS_BY_BBOX: &str = r#"
    SELECT l.id, l.name, l.description, l.category_id, c.name AS category_name,
           l.address, l.city, CAST(l.rating_avg AS DOUBLE PRECISION) AS rating_avg,
           l.rating_count, l.status, l.is_verified, ST_AsText(l.coordinates) AS coordinates,
           l.created_at,
           to_jsonb(l)->>'photos'     AS photos,
           to_jsonb(l)->>'source_url' AS source_url
    FROM locations l
    LEFT JOIN location_categories c ON c.id::text = l.category_id::text
    WHERE ST_Intersects(l.coordinates::geometry, ST_MakeEnvelope($1, $2, $3, $4, 4326))
    LIMIT 5000
"#;

const DB_SELECT_LOCATIONS_BY_CATEGORY: &str = r#"
    SELECT l.id, l.name, l.description, l.category_id, c.name AS category_name,
           l.address, l.city, CAST(l.rating_avg AS DOUBLE PRECISION) AS rating_avg,
           l.rating_count, l.status, l.is_verified, ST_AsText(l.coordinates) AS coordinates,
           l.created_at,
           to_jsonb(l)->>'photos'     AS photos,
           to_jsonb(l)->>'source_url' AS source_url
    FROM locations l
    LEFT JOIN location_categories c ON c.id::text = l.category_id::text
    WHERE (l.category_id = ANY($1) OR LOWER(TRIM(l.description)) = ANY($2))
      AND ST_Intersects(l.coordinates::geometry, ST_MakeEnvelope($3, $4, $5, $6, 4326))
    LIMIT 5000
"#;



const DB_SELECT_POI_BY_ID: &str = r#"
    SELECT id, name, description, type_id, address, city, ST_AsText(location) AS location,
           status, verified, CAST(rating_avg AS DOUBLE PRECISION) AS rating_avg, rating_count,
           created_at,
           to_jsonb(map_points)->>'photos'     AS photos,
           to_jsonb(map_points)->>'source_url' AS source_url
    FROM map_points
    WHERE id::text = $1 AND deleted_at IS NULL
"#;

const DB_SELECT_NEARBY_POIS: &str = r#"
    SELECT id, name, description, type_id, address, city, ST_AsText(location) AS location,
           status, verified, CAST(rating_avg AS DOUBLE PRECISION) AS rating_avg, rating_count, created_at
    FROM map_points
    WHERE ST_DWithin(location, ST_SetSRID(ST_MakePoint($1, $2), 4326)::geography, $3)
    ORDER BY ST_Distance(location, ST_SetSRID(ST_MakePoint($1, $2), 4326)::geography)
    LIMIT 20
"#;

const DB_SELECT_STEM_LABS: &str = r#"
    SELECT id, name, ST_AsText(location_point) AS location_point,
           location_point_text AS location_point_text, description,
           FALSE AS is_verified
    FROM stem_labs WHERE location_point IS NOT NULL LIMIT 5000
"#;

const DB_SELECT_GREEN_CHALLENGES: &str = r#"
    SELECT id, title AS name, description,
           CAST(lat AS DOUBLE PRECISION) AS lat, CAST(lng AS DOUBLE PRECISION) AS lng, address,
           status
    FROM green_challenges
    WHERE lat IS NOT NULL AND lng IS NOT NULL AND status = 'active'
    LIMIT 5000
"#;

const DB_SELECT_SUMMER_CAMPAIGNS: &str = r#"
    SELECT id, name, description, CAST(lat AS DOUBLE PRECISION) AS lat,
           CAST(lng AS DOUBLE PRECISION) AS lng, location
    FROM summer_campaigns WHERE lat IS NOT NULL AND lng IS NOT NULL LIMIT 5000
"#;

const DB_SELECT_WIFI_LOCATIONS: &str = r#"
    SELECT l.id::text AS id, l.name, l.address,
           l.is_verified AS verified, l.created_by, l.created_at,
           ST_AsText(l.coordinates) AS coordinates,
           l.description
    FROM locations l
    WHERE l.category_id = 6
    ORDER BY l.created_at DESC
    LIMIT 5000
"#;

const DB_SELECT_DONATION_CAMPAIGNS: &str = r#"
    SELECT id, title AS name, description, ST_AsText(location_point) AS location_point,
           address, status,
           CAST(target_amount AS DOUBLE PRECISION) AS target_amount,
           CAST(current_amount AS DOUBLE PRECISION) AS current_amount
    FROM donation_campaigns WHERE location_point IS NOT NULL AND status = 'active' LIMIT 5000
"#;

/// Ghim "việc làm" — chỉ tin đang tuyển (`status='active'`). Bảng `jobs` chỉ có
/// tên địa danh dạng text (không có lat/lng), nên toạ độ được suy ra bằng
/// `province_anchor` (§26: không bịa toạ độ).
const DB_SELECT_JOB_PINS: &str = r#"
    SELECT id::text AS id, title, description, company_name, location, salary_range,
           CAST(application_deadline AS TEXT) AS application_deadline,
           CAST(created_at AS TEXT) AS created_at
    FROM jobs
    WHERE status = 'active'
    ORDER BY created_at DESC
    LIMIT 5000
"#;

/// Ghim "cuộc thi / hackathon" — bảng `hackathons` không có địa chỉ hay toạ độ,
/// nên cũng neo theo địa danh nhắc trong tiêu đề/mô tả.
const DB_SELECT_HACKATHON_PINS: &str = r#"
    SELECT id::text AS id, title, description, status,
           CAST(start_date AS TEXT) AS start_date, CAST(end_date AS TEXT) AS end_date
    FROM hackathons
    ORDER BY start_date DESC
    LIMIT 5000
"#;

/// "Chợ chia sẻ" pins come from two tables: `shared_items` (community listings)
/// and `resources` (Resource Exchange AI — sách/thiết bị/giờ tình nguyện). The
/// map used to read only `shared_items`, which is intentionally empty (§6), so
/// the layer always showed 0 pins while the exchange page listed real items.
const DB_SELECT_SHARED_ITEMS: &str = r#"
    SELECT id::text AS id, name, description, category,
           CAST(lat AS DOUBLE PRECISION) AS lat, CAST(lng AS DOUBLE PRECISION) AS lng,
           address, status
    FROM shared_items
    WHERE lat IS NOT NULL AND lng IS NOT NULL AND status = 'available'
    UNION ALL
    SELECT id::text AS id, title AS name, description, type AS category,
           CAST(lat AS DOUBLE PRECISION) AS lat, CAST(lng AS DOUBLE PRECISION) AS lng,
           location AS address, status
    FROM resources
    WHERE lat IS NOT NULL AND lng IS NOT NULL AND status = 'available'
"#;

const DB_INSERT_POI: &str = r#"
    INSERT INTO map_points (name, description, address, type_id,
                            status, location, created_by, created_at, updated_at)
    VALUES ($1,$2,$3,$4,'pending',ST_SetSRID(ST_MakePoint($5, $6), 4326),$7::uuid,NOW(),NOW())
    RETURNING id, name, description, type_id, address, city, status, created_at
"#;

const DB_SELECT_FLOOD_ZONES: &str = r#"
    SELECT id::text AS id, name, risk_level, ST_AsText(coordinates) AS coordinates,
           metadata, created_at, updated_at
    FROM flood_zones
"#;

// ---------------------------------------------------------------------------
// DTOs
// ---------------------------------------------------------------------------

#[derive(Debug, Clone, Deserialize)]
pub struct PoiBoundsQuery {
    pub category: Option<String>,
    #[serde(alias = "minLat")]
    pub min_lat: Option<String>,
    #[serde(alias = "maxLat")]
    pub max_lat: Option<String>,
    #[serde(alias = "minLng")]
    pub min_lng: Option<String>,
    #[serde(alias = "maxLng")]
    pub max_lng: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct BaylonBounds {
    pub min_lat: Option<f64>,
    pub max_lat: Option<f64>,
    pub min_lng: Option<f64>,
    pub max_lng: Option<f64>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct CreatePoiForm {
    pub name: String,
    pub description: Option<String>,
    pub address: Option<String>,
    pub category: String,
    pub lat: f64,
    pub lng: f64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct AiAnalysisForm {
    pub query: String,
    pub context: Option<serde_json::Value>,
    #[serde(alias = "minLat")]
    pub min_lat: Option<f64>,
    #[serde(alias = "maxLat")]
    pub max_lat: Option<f64>,
    #[serde(alias = "minLng")]
    pub min_lng: Option<f64>,
    #[serde(alias = "maxLng")]
    pub max_lng: Option<f64>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct SafeRouteQuery {
    pub lng1: Option<String>,
    pub lat1: Option<String>,
    pub lng2: Option<String>,
    pub lat2: Option<String>,
    pub avoid_flood: Option<String>,
    pub avoid_traffic: Option<String>,
    pub safety_weight: Option<String>,
    pub max_distance_km: Option<String>,
}

/// Các tham số phụ (OSRM `alternatives`/`steps`/`overview`, `avoid_flood`,
/// `avoid_traffic`, `date`) gửi lên nhưng `get_route` không dùng lại.
#[allow(dead_code)]
#[derive(Debug, Clone, Deserialize)]
pub struct RouteQuery {
    pub lng1: String,
    pub lat1: String,
    pub lng2: String,
    pub lat2: String,
    pub alternatives: Option<String>,
    pub steps: Option<String>,
    pub overview: Option<String>,
    pub avoid_flood: Option<String>,
    pub avoid_traffic: Option<String>,
    pub date: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ClimateRiskQuery {
    #[serde(alias = "minLat")]
    pub min_lat: Option<String>,
    #[serde(alias = "maxLat")]
    pub max_lat: Option<String>,
    #[serde(alias = "minLng")]
    pub min_lng: Option<String>,
    #[serde(alias = "maxLng")]
    pub max_lng: Option<String>,
    pub lat: Option<String>,
    pub lng: Option<String>,
    #[serde(alias = "radiusKm")]
    pub radius_km: Option<String>,
    pub date: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ClimateAlternativesForm {
    pub lat: Option<f64>,
    pub lng: Option<f64>,
    #[serde(alias = "minLat")]
    pub min_lat: Option<f64>,
    #[serde(alias = "maxLat")]
    pub max_lat: Option<f64>,
    #[serde(alias = "minLng")]
    pub min_lng: Option<f64>,
    #[serde(alias = "maxLng")]
    pub max_lng: Option<f64>,
    #[serde(alias = "radiusKm")]
    pub radius_km: Option<f64>,
    pub category: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct DataGapsQuery {
    #[serde(alias = "gridSizeKm")]
    pub grid_size_km: Option<String>,
    #[serde(alias = "topN")]
    pub top_n: Option<String>,
    #[serde(alias = "minLat")]
    pub min_lat: Option<String>,
    #[serde(alias = "maxLat")]
    pub max_lat: Option<String>,
    #[serde(alias = "minLng")]
    pub min_lng: Option<String>,
    #[serde(alias = "maxLng")]
    pub max_lng: Option<String>,
    pub categories: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ResourceOptQuery {
    pub budget: Option<String>,
    pub coverage_radius_km: Option<String>,
    pub center_lat: Option<String>,
    pub center_lng: Option<String>,
    pub region_radius_km: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct NlSearchQuery {
    pub q: String,
    pub limit: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct SurveyQuery {
    pub current_lat: Option<String>,
    pub current_lng: Option<String>,
    pub min_lat: Option<String>,
    pub max_lat: Option<String>,
    pub min_lng: Option<String>,
    pub max_lng: Option<String>,
    pub grid_size_km: Option<String>,
    pub top_n: Option<String>,
    pub survey_time_hours: Option<String>,
    pub surveyor_speed_kmh: Option<String>,
    pub influence_radius_km: Option<String>,
    pub spatial_weight: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct NearestRoadQuery {
    pub lng: String,
    pub lat: String,
}

#[derive(Debug, Clone, Deserialize)]
pub struct DistanceTableQuery {
    pub sources: String,
    pub destinations: String,
}

/// `date` gửi lên từ client (trung bình) nhưng `get_flood_zones` không dùng.
#[allow(dead_code)]
#[derive(Debug, Clone, Deserialize)]
pub struct FloodZonesQuery {
    pub date: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct GapForecastQuery {
    pub region: Option<String>,
    pub steps: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct TrafficSegmentsQuery {
    pub bounds: Option<String>,
}

#[derive(Debug, Deserialize, Serialize)]
pub struct SafeRoutePreferences {
    pub avoid_flood: bool,
    pub avoid_traffic: bool,
    pub safety_weight: f64,
    pub max_distance_km: Option<f64>,
}

#[derive(Debug, Serialize)]
pub struct FeaturedPin {
    pub id: String,
    pub name: String,
    pub category: String,
    pub lat: f64,
    pub lng: f64,
    pub description: Option<String>,
    pub address: Option<String>,
    pub status: Option<String>,
    #[serde(rename = "isVerified")]
    pub is_verified: bool,
    #[serde(rename = "targetAmount")]
    pub target_amount: Option<f64>,
    #[serde(rename = "currentAmount")]
    pub current_amount: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub points: Option<i64>,
    #[serde(rename = "featureLink")]
    pub feature_link: String,
}

impl BaylonBounds {
    /// Whether the point is inside the queried bounds (any bound missing = include).
    ///
    /// Bounds are clamped to the Đồng Nai region (§43): the app only serves that
    /// province, so a request with no bounds or a wider box still cannot pull in
    /// points from Ho Chi Minh / Hà Nội / other provinces.
    fn includes(&self, lat: f64, lng: f64) -> bool {
        let mut ok = true;
        if let Some(min_lat) = self.min_lat {
            ok &= lat >= min_lat;
        }
        if let Some(max_lat) = self.max_lat {
            ok &= lat <= max_lat;
        }
        if let Some(min_lng) = self.min_lng {
            ok &= lng >= min_lng;
        }
        if let Some(max_lng) = self.max_lng {
            ok &= lng <= max_lng;
        }
        ok && DONG_NAI_BOUNDS.includes(lat, lng)
    }
}

/// Ranh giới "Thành phố Đồng Nai" (Đồng Nai + Bình Dương + Bà Rịa–Vũng Tàu).
///
/// Nguồn: `frontend/public/geo/dong-nai-focus.json` (geoBoundaries VNM-ADM1
/// simplified, CC BY 4.0), làm tròn 4 chữ số. Bbox là hình chữ nhật nên **không
/// đủ** — vùng này bao quanh TP.HCM ở phía tây; phải test point-in-polygon.
struct DongNaiBounds;

impl DongNaiBounds {
    /// (lng, lat) của từng vòng ngoài — một vòng cho mỗi tỉnh cũ.
    const RINGS: &'static [&'static [(f64, f64)]] = &[
    &[(107.4923, 10.7196), (107.4917, 10.7223), (107.4973, 10.7394), (107.5074, 10.7493), (107.5018, 10.7642), (107.5069, 10.7753), (107.5119, 10.7792), (107.5243, 10.7814), (107.5361, 10.7880), (107.5440, 10.7974), (107.5513, 10.8129), (107.5524, 10.8267), (107.5412, 10.8565), (107.5395, 10.8808), (107.5440, 10.9106), (107.5412, 10.9255), (107.5412, 10.9443), (107.5310, 10.9677), (107.5301, 10.9841), (107.5231, 10.9987), (107.5038, 11.0117), (107.4853, 11.0160), (107.4616, 11.0186), (107.4379, 11.0255), (107.4238, 11.0307), (107.3983, 11.0462), (107.4335, 11.0893), (107.4458, 11.0971), (107.4493, 11.1143), (107.4449, 11.1264), (107.4405, 11.1514), (107.4642, 11.1799), (107.4809, 11.2178), (107.4923, 11.2333), (107.5143, 11.2462), (107.5310, 11.2747), (107.5284, 11.3238), (107.5319, 11.3488), (107.5345, 11.3571), (107.5120, 11.3735), (107.5022, 11.3834), (107.4902, 11.3989), (107.4876, 11.4157), (107.4848, 11.4240), (107.4800, 11.4293), (107.4740, 11.4312), (107.4664, 11.4299), (107.4554, 11.4247), (107.4462, 11.4244), (107.4392, 11.4281), (107.4348, 11.4330), (107.4380, 11.4442), (107.4421, 11.4501), (107.4490, 11.4544), (107.4645, 11.4743), (107.4652, 11.4792), (107.4573, 11.4876), (107.4519, 11.4966), (107.4447, 11.5019), (107.4354, 11.5063), (107.4140, 11.5142), (107.3976, 11.5180), (107.3846, 11.5172), (107.3763, 11.5224), (107.3731, 11.5291), (107.3607, 11.5416), (107.3465, 11.5476), (107.3136, 11.5464), (107.3060, 11.5426), (107.2568, 11.5322), (107.2243, 11.5236), (107.1707, 11.5064), (107.1408, 11.4987), (107.1048, 11.4840), (107.0837, 11.4702), (107.0705, 11.4427), (107.0714, 11.4091), (107.0521, 11.3798), (107.0336, 11.3574), (106.9703, 11.3109), (106.9495, 11.3054), (106.9440, 11.3040), (106.9325, 11.2773), (106.9211, 11.2566), (106.9062, 11.2204), (106.9000, 11.2143), (106.9000, 11.1928), (106.9150, 11.1790), (106.9369, 11.1643), (106.9492, 11.1359), (106.9492, 11.1074), (106.9369, 11.0565), (106.9097, 11.0194), (106.8763, 11.0134), (106.8499, 11.0169), (106.8113, 11.0194), (106.7831, 11.0056), (106.7673, 10.9824), (106.7700, 10.9522), (106.7743, 10.9245), (106.8033, 10.9107), (106.8113, 10.9098), (106.8244, 10.9082), (106.8411, 10.8831), (106.8429, 10.8512), (106.8701, 10.8210), (106.8772, 10.8029), (106.8701, 10.7787), (106.8631, 10.7692), (106.8473, 10.7536), (106.8280, 10.7433), (106.7946, 10.7303), (106.7726, 10.7157), (106.7471, 10.7018), (106.7286, 10.6889), (106.7374, 10.6630), (106.7533, 10.6422), (106.7849, 10.6267), (106.8165, 10.6146), (106.8359, 10.6112), (106.8534, 10.6112), (106.8798, 10.6077), (106.8904, 10.5982), (106.9009, 10.5818), (106.9114, 10.5740), (106.9343, 10.5585), (106.9703, 10.5446), (106.9835, 10.5498), (106.9888, 10.5619), (106.9844, 10.5783), (106.9844, 10.5878), (106.9879, 10.5991), (107.0072, 10.6060), (107.0037, 10.6215), (107.0107, 10.6371), (107.0231, 10.6509), (107.0354, 10.6578), (107.0784, 10.6414), (107.0986, 10.6517), (107.1197, 10.6673), (107.1276, 10.6932), (107.1285, 10.7079), (107.1311, 10.7174), (107.1593, 10.7295), (107.1733, 10.7416), (107.1883, 10.7441), (107.2067, 10.7303), (107.2322, 10.7234), (107.2638, 10.7182), (107.2788, 10.7062), (107.2814, 10.6837), (107.2946, 10.6552), (107.3280, 10.6569), (107.3429, 10.6751), (107.3596, 10.7044), (107.3860, 10.7407), (107.4053, 10.7571), (107.4203, 10.7545), (107.4475, 10.7424), (107.4765, 10.7226), (107.4923, 10.7196)],
    &[(106.4644, 11.1296), (106.4682, 11.1272), (106.4764, 11.1342), (106.4914, 11.1342), (106.5037, 11.1298), (106.5186, 11.0953), (106.5221, 11.0626), (106.5274, 11.0574), (106.5502, 11.0479), (106.5713, 11.0436), (106.6003, 11.0315), (106.6118, 11.0108), (106.6179, 10.9918), (106.6337, 10.9565), (106.6715, 10.9082), (106.6917, 10.8754), (106.7111, 10.8633), (106.7322, 10.8633), (106.7541, 10.8685), (106.7691, 10.8745), (106.8069, 10.8849), (106.8121, 10.9021), (106.8113, 10.9098), (106.8033, 10.9107), (106.7743, 10.9245), (106.7700, 10.9522), (106.7673, 10.9824), (106.7831, 11.0056), (106.8113, 11.0194), (106.8499, 11.0169), (106.8763, 11.0134), (106.9097, 11.0194), (106.9369, 11.0565), (106.9492, 11.1074), (106.9492, 11.1359), (106.9369, 11.1643), (106.9150, 11.1790), (106.9000, 11.1928), (106.9000, 11.2143), (106.9062, 11.2204), (106.9211, 11.2566), (106.9325, 11.2773), (106.9440, 11.3040), (106.9495, 11.3054), (106.9248, 11.3107), (106.9198, 11.3174), (106.9079, 11.3202), (106.8960, 11.3171), (106.8859, 11.3118), (106.8557, 11.2910), (106.8453, 11.2973), (106.8481, 11.3217), (106.8478, 11.3294), (106.8445, 11.3372), (106.8353, 11.3389), (106.8049, 11.3389), (106.7830, 11.3411), (106.7695, 11.3510), (106.7633, 11.3698), (106.7684, 11.3918), (106.7768, 11.3990), (106.7948, 11.4205), (106.7926, 11.4326), (106.7723, 11.4453), (106.7594, 11.4337), (106.7453, 11.4106), (106.6947, 11.3615), (106.6829, 11.3444), (106.6699, 11.3323), (106.6519, 11.3201), (106.6345, 11.3240), (106.6086, 11.3427), (106.5721, 11.3372), (106.5563, 11.3494), (106.5518, 11.3615), (106.5490, 11.3780), (106.5546, 11.3891), (106.5681, 11.4012), (106.5704, 11.4216), (106.5659, 11.4277), (106.5147, 11.4519), (106.4950, 11.4635), (106.4714, 11.4729), (106.4506, 11.4751), (106.4464, 11.4727), (106.4438, 11.4712), (106.4360, 11.4569), (106.3988, 11.4111), (106.3853, 11.3758), (106.3707, 11.3461), (106.3654, 11.3245), (106.3629, 11.3065), (106.3629, 11.2793), (106.3816, 11.2203), (106.4025, 11.1903), (106.4169, 11.1642), (106.4277, 11.1515), (106.4507, 11.1395), (106.4644, 11.1296)],
    &[(107.0072, 10.6060), (107.0113, 10.6034), (107.0220, 10.5918), (107.0243, 10.5802), (107.0158, 10.5581), (107.0226, 10.5470), (107.0310, 10.5415), (107.0147, 10.5072), (107.0143, 10.4937), (107.0282, 10.4668), (107.0395, 10.4585), (107.0586, 10.4408), (107.0738, 10.4381), (107.0997, 10.4359), (107.1086, 10.4259), (107.1081, 10.4088), (107.0946, 10.3988), (107.0670, 10.3899), (107.0625, 10.3700), (107.0635, 10.3606), (107.0758, 10.3346), (107.0828, 10.3268), (107.0907, 10.3320), (107.0995, 10.3441), (107.1109, 10.3536), (107.1382, 10.3692), (107.1540, 10.3830), (107.1725, 10.4046), (107.1812, 10.4098), (107.1883, 10.4081), (107.2076, 10.3977), (107.2164, 10.3882), (107.2322, 10.3761), (107.2524, 10.3770), (107.2718, 10.3899), (107.2858, 10.4029), (107.3025, 10.4245), (107.3236, 10.4401), (107.3368, 10.4548), (107.3552, 10.4608), (107.3816, 10.4651), (107.4317, 10.4651), (107.4493, 10.4712), (107.4642, 10.4876), (107.4827, 10.4962), (107.5126, 10.5058), (107.5249, 10.5222), (107.5424, 10.5377), (107.5459, 10.5440), (107.5436, 10.5544), (107.5333, 10.5686), (107.5153, 10.6217), (107.5080, 10.6515), (107.5074, 10.6642), (107.5035, 10.6819), (107.4923, 10.7196), (107.4765, 10.7226), (107.4475, 10.7424), (107.4203, 10.7545), (107.4053, 10.7571), (107.3860, 10.7407), (107.3596, 10.7044), (107.3429, 10.6751), (107.3280, 10.6569), (107.2946, 10.6552), (107.2814, 10.6837), (107.2788, 10.7062), (107.2638, 10.7182), (107.2322, 10.7234), (107.2067, 10.7303), (107.1883, 10.7441), (107.1733, 10.7416), (107.1593, 10.7295), (107.1311, 10.7174), (107.1285, 10.7079), (107.1276, 10.6932), (107.1197, 10.6673), (107.0986, 10.6517), (107.0784, 10.6414), (107.0354, 10.6578), (107.0231, 10.6509), (107.0107, 10.6371), (107.0037, 10.6215), (107.0072, 10.6060)],
    ];

    /// Ray-casting point-in-polygon trên cả 3 vòng.
    fn includes(&self, lat: f64, lng: f64) -> bool {
        for ring in Self::RINGS {
            if Self::inside_ring(*ring, lat, lng) {
                return true;
            }
        }
        false
    }

    fn inside_ring(ring: &[(f64, f64)], lat: f64, lng: f64) -> bool {
        let n = ring.len();
        if n < 3 {
            return false;
        }
        let mut inside = false;
        let mut j = n - 1;
        for i in 0..n {
            let (xi, yi) = ring[i];
            let (xj, yj) = ring[j];
            if (yi > lat) != (yj > lat) {
                let dy = yj - yi;
                if dy.abs() > f64::EPSILON {
                    let x_at = (xj - xi) * (lat - yi) / dy + xi;
                    if lng < x_at {
                        inside = !inside;
                    }
                }
            }
            j = i;
        }
        inside
    }
}

static DONG_NAI_BOUNDS: DongNaiBounds = DongNaiBounds;

// ---------------------------------------------------------------------------
// POIs
// ---------------------------------------------------------------------------

/// `GET /map/pois` — all POIs (map_points + locations), filtered by category
/// / bbox, de-duplicated server-side.
pub async fn get_pois(
    State(pool): State<DbPool>,
    Query(q): Query<PoiBoundsQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    list_pois(pool, q.category.as_ref().map(|s| s.to_string()), BaylonBounds::from(&q)).await
}

/// `GET /map/locations` — the same points + locations as `/map/pois` (mirrors
/// the old `findAllPois`, no category filter).
pub async fn get_locations(
    State(pool): State<DbPool>,
    Query(q): Query<PoiBoundsQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    list_pois(pool, None, BaylonBounds::from(&q)).await
}

/// `GET /map/safe-route` — routing with flood + traffic safety overlays.
pub async fn get_safe_route(
    Query(q): Query<SafeRouteQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let parse = |v: &Option<String>| -> Result<f64, AppError> {
        match v.as_ref().and_then(|s| s.parse().ok()) {
            Some(n) => Ok(n),
            None => Err(AppError::BadRequest(
                "Invalid coordinates. All lng/lat must be valid numbers.".to_string(),
            )),
        }
    };
    let (lng1, lat1) = (parse(&q.lng1)?, parse(&q.lat1)?);
    let (lng2, lat2) = (parse(&q.lng2)?, parse(&q.lat2)?);

    let route = route_impl(lng1, lat1, lng2, lat2).await?;
    let prefs = SafeRoutePreferences {
        avoid_flood: q.avoid_flood.as_deref().map_or(true, |v| v != "false"),
        avoid_traffic: q.avoid_traffic.as_deref().map_or(true, |v| v != "false"),
        safety_weight: q.safety_weight
            .as_ref()
            .and_then(|v| v.parse::<f64>().ok())
            .unwrap_or(0.3),
        max_distance_km: q.max_distance_km
            .as_ref()
            .and_then(|v| v.parse::<f64>().ok()),
    };

    Ok(Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
        "code": route
            .get("code")
            .cloned()
            .unwrap_or_else(|| serde_json::Value::String("Ok".to_string())),
        "routes": route.get("routes").cloned().unwrap_or_default(),
        "waypoints": route.get("waypoints").cloned().unwrap_or_default(),
        "preferences": serde_json::json!({
            "avoidFlood": prefs.avoid_flood,
            "avoidTraffic": prefs.avoid_traffic,
            "safetyWeight": prefs.safety_weight,
        }),
    }))))
}

/// The POI list (the map's `map_points` + `locations` union, de-duplicated
/// server-side) — reused by `/pois`, `/locations` and the resource
/// optimisation.
async fn list_pois(
    pool: DbPool,
    category: Option<String>,
    bounds: BaylonBounds,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let unique = collect_pois(&pool, category, bounds).await;
    Ok(Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
        "total": unique.len(),
        "items": unique,
    }))))
}

/// The single POI pipeline shared by `/map/pois`, `/map/locations`, the resource
/// optimisation **and** `/map/stats`. Keeping one implementation is what makes
/// `stats.categories[x]` equal the number of `x` pins the map actually draws.
///
/// An earlier `/map/stats` ran a second, independent SQL aggregate that tried to
/// reproduce the union + 200 m dedupe with a `dup` CTE. It drifted badly
/// (school 415 vs 833, university 13 vs 28) because the SQL counted the same
/// `map_points` row once per near-by `locations` match, so the subtraction
/// removed rows twice. Counting the produced rows cannot drift: the numbers are
/// the rows themselves.
async fn collect_pois(
    pool: &DbPool,
    category: Option<String>,
    bounds: BaylonBounds,
) -> Vec<serde_json::Value> {
    let category = category.filter(|s| s.trim().is_ascii() && !matches!(s.as_str(), "all" | "All" | "Tất cả"));
    let mut rows: Vec<serde_json::Value> = Vec::new();

    if let Some(cat) = category {
        // category filter on `map_points.type_id` (+ the raw OSM type words
        // that describe the category)
        let aliases = location_description_aliases(&cat);
        if let Some(type_id) = category_to_type_id(Some(&cat)) {
            // `map_points.description` may hold the raw OSM type; match the same
            // alias set the `locations` branch uses.
            if let Ok(result) = crate::db::query(DB_SELECT_POIS_BY_TYPE_ID)
                .bind(&type_id)
                .bind(&aliases)
                .fetch_all(pool.db())
                .await
            {
                for row in result {
                    rows.push(map_point_to_poi_row(&row));
                }
            }
        }

        // locations: `category_id` OR the raw OSM description alias. Most OSM
        // rows have `category_id IS NULL` and only carry the type in
        // `description` (`school`, `wifi_park`, …), so filtering on category_id
        // alone returned fewer pins than the unfiltered list (§44).
        let loc_ids: Vec<i32> = category_to_location_ids(Some(&cat))
            .map(|ids| ids.to_vec())
            .unwrap_or_default();
        if !aliases.is_empty() || !loc_ids.is_empty() {
            if let Ok(result) = crate::db::query(DB_SELECT_LOCATIONS_BY_CATEGORY)
                .bind(loc_ids)
                .bind(&aliases)
                .bind(&bounds.min_lng.unwrap_or(-90.0))
                .bind(&bounds.min_lat.unwrap_or(-90.0))
                .bind(&bounds.max_lng.unwrap_or(180.0))
                .bind(&bounds.max_lat.unwrap_or(90.0))
                .fetch_all(pool.db())
                .await
            {
                for row in result {
                    if let Some(poi) = location_to_poi_row(&row) {
                        rows.push(poi);
                    }
                }
            }
        }
    } else {
        // whole map: map_points + locations
        if let Ok(result) = crate::db::query(DB_SELECT_POIS_BY_BBOX)
            .bind(&bounds.min_lng.unwrap_or(-90.0))
            .bind(&bounds.min_lat.unwrap_or(-90.0))
            .bind(&bounds.max_lng.unwrap_or(180.0))
            .bind(&bounds.max_lat.unwrap_or(90.0))
            .fetch_all(pool.db())
            .await
        {
            for row in result {
                rows.push(map_point_to_poi_row(&row));
            }
        }

        if let Ok(result) = crate::db::query(DB_SELECT_LOCATIONS_BY_BBOX)
            .bind(&bounds.min_lng.unwrap_or(-90.0))
            .bind(&bounds.min_lat.unwrap_or(-90.0))
            .bind(&bounds.max_lng.unwrap_or(180.0))
            .bind(&bounds.max_lat.unwrap_or(90.0))
            .fetch_all(pool.db())
            .await
        {
            for row in result {
                if let Some(poi) = location_to_poi_row(&row) {
                    rows.push(poi);
                }
            }
        }
    }

    // Drop synthetic rows produced by the old Tavily coordinate-regex path
    // (names like "market tại 10.9300,106.8300" or "AI trả lời: ...").
    rows.retain(|row| {
        let name = row.get("name").and_then(|v| v.as_str()).unwrap_or("");
        !is_synthetic_poi_name(name)
    });

    // §43: chỉ trả POI trong vùng "Thành phố Đồng Nai". Bbox trong SQL là hình
    // chữ nhật và vùng này bao quanh TP.HCM, nên phải lọc theo đa giác thật
    // (nếu không, điểm của TP.HCM vẫn lọt vào khi client không gửi bbox).
    rows.retain(|row| {
        let lat = row.get("lat").and_then(|v| v.as_f64());
        let lng = row.get("lng").and_then(|v| v.as_f64());
        match (lat, lng) {
            (Some(lat), Some(lng)) => DONG_NAI_BOUNDS.includes(lat, lng),
            _ => false,
        }
    });

    // Server-side dedupe (merging near-duplicate POIs).
    deduplicate_pois(rows)
}

/// Get ALL POIs (map_points + locations) — used by the resource optimisation,
/// the survey planner and `/map/stats`.
async fn list_all_pois(pool: DbPool) -> Vec<serde_json::Value> {
    let full = BaylonBounds {
        min_lat: Some(-90.0),
        max_lat: Some(90.0),
        min_lng: Some(-180.0),
        max_lng: Some(180.0),
    };
    collect_pois(&pool, None, full).await
}

impl From<&PoiBoundsQuery> for BaylonBounds {
    fn from(q: &PoiBoundsQuery) -> Self {
        Self {
            min_lat: q.min_lat.as_ref().and_then(|v| v.parse().ok()),
            max_lat: q.max_lat.as_ref().and_then(|v| v.parse().ok()),
            min_lng: q.min_lng.as_ref().and_then(|v| v.parse().ok()),
            max_lng: q.max_lng.as_ref().and_then(|v| v.parse().ok()),
        }
    }
}

/// `POST /map/pois` — create a POI (JWT guarded, mirrors `createPoi` + the
/// ai-service embed callback).
pub async fn create_poi(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<CreatePoiForm>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let user = authenticated_user(user)?;
    let type_id: i64 = match category_to_type_id(Some(&form.category)) {
        Some(t) => t,
        None => 0,
    };
    let inserted = crate::db::query(DB_INSERT_POI)
        .bind(&form.name)
        .bind(&form.description)
        .bind(&form.address)
        .bind(&type_id)
        .bind(&form.lng)
        .bind(&form.lat)
        .bind(&user.id)
        .fetch_one(pool.db())
        .await
        .map_err(AppError::from)?;

    Ok(Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
        "id": crate::db::text(&inserted, "id"),
        "name": crate::db::text(&inserted, "name"),
        "category": type_id_to_category(crate::db::int(&inserted, "type_id")),
        "status": crate::db::text(&inserted, "status"),
        "message": "Point of interest created successfully",
    }))))
}

/// `GET /map/categories` — the category list shown in the Map Hub sidebar.
pub async fn get_categories() -> Result<Json<ApiResponse<Vec<String>>>, AppError> {
    Ok(Json(ApiResponse::ok(vec![
        "university".to_string(),
        "school".to_string(),
        "library".to_string(),
        "bookstore".to_string(),
        "lab".to_string(),
        "wifi".to_string(),
        "green".to_string(),
        "cafe".to_string(),
        "restaurant".to_string(),
        "market".to_string(),
        "convenience".to_string(),
        "park".to_string(),
    ])))
}

// ---------------------------------------------------------------------------
// POI details
// ---------------------------------------------------------------------------

/// `GET /map/poi/:id` — the school/detail page.
pub async fn get_poi_details(
    State(pool): State<DbPool>,
    Path(id): Path<String>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let poi = crate::db::query(DB_SELECT_POI_BY_ID)
        .bind(&id)
        .fetch_optional(pool.db())
        .await
        .map_err(AppError::from)?;

    // Nearby POIs (ST_DWithin, 3km = 3000m) — read first so the `poi` borrow
    // is not live when `poi.map(...)` moves it below.
    let nearby: Vec<serde_json::Value> = match poi.as_ref() {
        Some(p) => {
            let loc = crate::db::opt_text(&p, "location");
            let lat = lat_of_point(loc.as_deref());
            let lng = lng_of_point(loc.as_deref());
            match crate::db::query(DB_SELECT_NEARBY_POIS)
                .bind(&lng)
                .bind(&lat)
                .bind(&3000.0)
                .fetch_all(pool.db())
                .await
            {
                Ok(rows) => rows
                    .iter()
                    .map(|row| serde_json::json!({
                        "id": crate::db::text(&row, "id"),
                        "name": crate::db::text(&row, "name"),
                        "category": type_id_to_category(crate::db::int(&row, "type_id")),
                        "lat": lat_of_point(crate::db::opt_text(&row, "location").as_deref()),
                        "lng": lng_of_point(crate::db::opt_text(&row, "location").as_deref()),
                        "address": crate::db::opt_text(&row, "address"),
                    }))
                    .collect(),
                Err(e) => {
                    error!("nearby pois query failed: {}", e);
                    Vec::new()
                }
            }
        }
        None => Vec::new(),
    };

    let details = poi.map(|row| {
        serde_json::json!({
            "id": crate::db::text(&row, "id"),
            "name": crate::db::text(&row, "name"),
            "category": type_id_to_category(crate::db::int(&row, "type_id")),
            "lat": lat_of_point(crate::db::opt_text(&row, "location").as_deref()),
            "lng": lng_of_point(crate::db::opt_text(&row, "location").as_deref()),
            "address": crate::db::opt_text(&row, "address"),
            "description": crate::db::opt_text(&row, "description"),
            "city": crate::db::opt_text(&row, "city"),
            "rating_avg": crate::db::opt_num(&row, "rating_avg"),
            "rating_count": crate::db::opt_int(&row, "rating_count"),
            "status": crate::db::opt_text(&row, "status"),
            "verified": crate::db::opt_flag(&row, "verified"),
            "photos": photos_of(&row),
            "source_url": crate::db::opt_text(&row, "source_url"),
        })
    });

    Ok(Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
        "poi": details.unwrap_or(serde_json::Value::Null),
        "nearby": nearby,
    }))))
}

// ---------------------------------------------------------------------------
// Featured pins
// ---------------------------------------------------------------------------

/// `GET /map/featured-pins` — the star pins rendered on the Map Hub. There is
/// no `featured_pins` table in the Postgres schema; the old backend merged the
/// same tables the feature pages live off (stem labs, green challenges,
/// summer campaigns, the wifi locations, donation campaigns and shared items).
pub async fn get_featured_pins(
    Query(q): Query<PoiBoundsQuery>,
    State(pool): State<DbPool>,
) -> Result<Json<ApiResponse<Vec<FeaturedPin>>>, AppError> {
    let bounds = BaylonBounds::from(&q);
    let mut pins: Vec<FeaturedPin> = Vec::new();

    // 1. stem labs (equipment + science centres).
    for row in crate::db::query(DB_SELECT_STEM_LABS)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?
    {
        let (lng, lat) = match parse_ewkt_point(crate::db::opt_text(&row, "location_point").as_deref()) {
            Some(c) => c,
            None => continue,
        };
        if !is_valid_latlng(lat, lng) || !bounds.includes(lat, lng) {
            continue;
        }
        pins.push(FeaturedPin {
            id: format!("stem-{}", crate::db::text(&row, "id")),
            name: crate::db::text(&row, "name"),
            category: "stem".to_string(),
            lat,
            lng,
            description: crate::db::opt_text(&row, "description"),
            address: crate::db::opt_text(&row, "location_point_text"),
            status: None,
            is_verified: crate::db::flag(&row, "is_verified"),
            target_amount: None,
            current_amount: None,
            points: None,
            feature_link: feature_link_for("stem").to_string(),
        });
    }

    // 2. green challenges (active reforestation / park actions).
    for row in crate::db::query(DB_SELECT_GREEN_CHALLENGES)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?
    {
        let lat = crate::db::num(&row, "lat");
        let lng = crate::db::num(&row, "lng");
        if !is_valid_latlng(lat, lng) || !bounds.includes(lat, lng) {
            continue;
        }
        pins.push(FeaturedPin {
            id: format!("green-{}", crate::db::text(&row, "id")),
            name: crate::db::text(&row, "name"),
            category: "green".to_string(),
            lat,
            lng,
            description: crate::db::opt_text(&row, "description"),
            address: crate::db::opt_text(&row, "address"),
            status: crate::db::opt_text(&row, "status"),
            is_verified: false,
            target_amount: None,
            current_amount: None,
            points: None,
            feature_link: feature_link_for("green").to_string(),
        });
    }

    // 3. summer campaigns.
    for row in crate::db::query(DB_SELECT_SUMMER_CAMPAIGNS)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?
    {
        let lat = crate::db::num(&row, "lat");
        let lng = crate::db::num(&row, "lng");
        if !is_valid_latlng(lat, lng) || !bounds.includes(lat, lng) {
            continue;
        }
        pins.push(FeaturedPin {
            id: format!("summer-{}", crate::db::text(&row, "id")),
            name: crate::db::text(&row, "name"),
            category: "summer".to_string(),
            lat,
            lng,
            description: crate::db::opt_text(&row, "description"),
            address: Some(crate::db::opt_text(&row, "location").unwrap_or_default()),
            status: None,
            is_verified: false,
            target_amount: None,
            current_amount: None,
            points: None,
            feature_link: feature_link_for("summer").to_string(),
        });
    }

    // 4. wifi locations (description or name mentions wifi).
    for row in crate::db::query(DB_SELECT_WIFI_LOCATIONS)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?
    {
        let (lng, lat) = match parse_ewkt_point(crate::db::opt_text(&row, "coordinates").as_deref()) {
            Some(c) => c,
            None => continue,
        };
        if !is_valid_latlng(lat, lng) || !bounds.includes(lat, lng) {
            continue;
        }
        pins.push(FeaturedPin {
            id: format!("wifi-{}", crate::db::text(&row, "id")),
            name: crate::db::text(&row, "name"),
            category: "wifi".to_string(),
            lat,
            lng,
            description: crate::db::opt_text(&row, "description"),
            address: crate::db::opt_text(&row, "address"),
            status: None,
            is_verified: crate::db::flag(&row, "verified"),
            target_amount: None,
            current_amount: None,
            points: None,
            feature_link: feature_link_for("wifi").to_string(),
        });
    }

    // 5. donation campaigns.
    for row in crate::db::query(DB_SELECT_DONATION_CAMPAIGNS)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?
    {
        let (lng, lat) = match parse_ewkt_point(crate::db::opt_text(&row, "location_point").as_deref()) {
            Some(c) => c,
            None => continue,
        };
        if !is_valid_latlng(lat, lng) || !bounds.includes(lat, lng) {
            continue;
        }
        pins.push(FeaturedPin {
            id: format!("donate-{}", crate::db::text(&row, "id")),
            name: crate::db::text(&row, "name"),
            category: "donate".to_string(),
            lat,
            lng,
            description: crate::db::opt_text(&row, "description"),
            address: crate::db::opt_text(&row, "address"),
            status: crate::db::opt_text(&row, "status"),
            is_verified: false,
            target_amount: crate::db::opt_num(&row, "target_amount"),
            current_amount: crate::db::opt_num(&row, "current_amount"),
            points: None,
            feature_link: feature_link_for("donate").to_string(),
        });
    }

    // 6. shared items (marketplace donations left on the map).
    for row in crate::db::query(DB_SELECT_SHARED_ITEMS)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?
    {
        let lat = crate::db::num(&row, "lat");
        let lng = crate::db::num(&row, "lng");
        if !is_valid_latlng(lat, lng) || !bounds.includes(lat, lng) {
            continue;
        }
        let desc = match crate::db::opt_text(&row, "category") {
            Some(cat) => match crate::db::opt_text(&row, "description") {
                Some(d) => format!("{} · {}", cat, d),
                None => cat,
            },
            None => match crate::db::opt_text(&row, "description") {
                Some(d) => d,
                None => String::new(),
            },
        };
        pins.push(FeaturedPin {
            id: format!("market-{}", crate::db::text(&row, "id")),
            name: crate::db::text(&row, "name"),
            category: "market".to_string(),
            lat,
            lng,
            description: Some(desc),
            address: crate::db::opt_text(&row, "address"),
            status: crate::db::opt_text(&row, "status"),
            is_verified: false,
            target_amount: None,
            current_amount: None,
            points: None,
            feature_link: feature_link_for("market").to_string(),
        });
    }

    // 7 + 8. job listings and hackathons — see `collect_news_pins`.
    pins.extend(collect_news_pins(&pool, bounds).await?);

    Ok(Json(ApiResponse::<Vec<FeaturedPin>>::ok(pins)))
}

/// Job + hackathon pins — the two **nationwide** feeds whose rows only become a
/// pin when they name a place inside the province. Split out of
/// `get_featured_pins` so `/map/stats` can count the very same rows: a stats
/// number that is computed by a second SQL query drifts from what the map
/// draws (job 96 counted vs 26 drawn), exactly like `stats.categories` did.
async fn collect_news_pins(
    pool: &DbPool,
    bounds: BaylonBounds,
) -> Result<Vec<FeaturedPin>, AppError> {
    let mut pins: Vec<FeaturedPin> = Vec::new();
    // 7. job listings — bảng `jobs` không có toạ độ, nên neo theo địa danh.
    // CHỈ đọc `location` rồi `title`: `description` bị loại có chủ ý (một tin ở
    // Hà Nội có thể nhắc "chi nhánh Đồng Nai" trong mô tả → ghim sẽ nằm sai
    // tỉnh). Không xác định được địa danh → bỏ dòng (§26).
    let mut drawn_at: std::collections::HashMap<(i64, i64), usize> =
        std::collections::HashMap::new();
    for row in crate::db::query(DB_SELECT_JOB_PINS)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?
    {
        let title = crate::db::text(&row, "title");
        let company = crate::db::opt_text(&row, "company_name").unwrap_or_default();
        let location = crate::db::opt_text(&row, "location").unwrap_or_default();
        let (place, lat, lng) = match province_anchor_named(&location) {
            Some((name, lat, lng)) => (name, lat, lng),
            None => match province_anchor_named(&title) {
                Some((name, lat, lng)) => (name, lat, lng),
                None => continue,
            },
        };
        // Nhiều tin cùng một địa danh sẽ neo vào CÙNG toạ độ và chồng khít lên
        // nhau (Biên Hòa và Đồng Nai thậm chí dùng chung một điểm). Đếm theo
        // TOẠ ĐỘ chứ không theo tên, rồi rải bằng vòng xoắn ốc ~200 m/bước.
        let count = drawn_at
            .entry(((lat * 1e4) as i64, (lng * 1e4) as i64))
            .or_insert(0);
        let (lat, lng) = spiral_offset(lat, lng, *count);
        *count += 1;
        if !bounds.includes(lat, lng) {
            continue;
        }
        let mut blurb = String::new();
        if !company.is_empty() {
            blurb.push_str(&company);
        }
        if !location.is_empty() {
            if !blurb.is_empty() {
                blurb.push_str(" · ");
            }
            blurb.push_str(&location);
        }
        if let Some(salary) = crate::db::opt_text(&row, "salary_range") {
            if !salary.is_empty() {
                if !blurb.is_empty() {
                    blurb.push_str(" · ");
                }
                blurb.push_str(&salary);
            }
        }
        // Ngày đăng: `jobs` không có `published_at`, crawler ghi `created_at`.
        // Hiện ngày để người dùng biết tin còn mới hay không.
        if let Some(created) = crate::db::opt_text(&row, "created_at") {
            if let Some(day) = created.split(&[' ', 'T'][..]).next() {
                if !day.is_empty() {
                    if !blurb.is_empty() {
                        blurb.push_str(" · ");
                    }
                    blurb.push_str("Đăng ngày ");
                    blurb.push_str(day);
                }
            }
        }
        pins.push(FeaturedPin {
            id: format!("job-{}", crate::db::text(&row, "id")),
            name: title,
            category: "job".to_string(),
            lat,
            lng,
            description: if blurb.is_empty() { None } else { Some(blurb) },
            address: Some(anchor_display_name(place)),
            status: Some("active".to_string()),
            is_verified: false,
            target_amount: None,
            current_amount: None,
            points: None,
            feature_link: feature_link_for("job").to_string(),
        });
    }

    // 8. hackathons / cuộc thi — cùng quy tắc neo địa danh như job (dùng chung
    // `drawn_at` để các ghim ở cùng toạ độ không chồng lên ghim của lớp job).
    for row in crate::db::query(DB_SELECT_HACKATHON_PINS)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?
    {
        let title = crate::db::text(&row, "title");
        let description = crate::db::opt_text(&row, "description").unwrap_or_default();
        let blob = format!("{} {}", title, description);
        let (place, lat, lng) = match province_anchor_named(&blob) {
            Some((name, lat, lng)) => (name, lat, lng),
            None => continue,
        };
        // Ngày bắt đầu cuộc thi — cho biết sự kiện còn sắp diễn ra hay đã qua.
        let start_day = crate::db::opt_text(&row, "start_date")
            .and_then(|s| s.split(&[' ', 'T'][..]).next().map(|d| d.to_string()))
            .filter(|d| !d.is_empty());
        let count = drawn_at
            .entry(((lat * 1e4) as i64, (lng * 1e4) as i64))
            .or_insert(0);
        let (lat, lng) = spiral_offset(lat, lng, *count);
        *count += 1;
        if !bounds.includes(lat, lng) {
            continue;
        }
        let mut desc = description.clone();
        if let Some(day) = start_day {
            if !desc.is_empty() {
                desc.push_str(" · ");
            }
            desc.push_str("Khai mạc ");
            desc.push_str(&day);
        }
        pins.push(FeaturedPin {
            id: format!("hackathon-{}", crate::db::text(&row, "id")),
            name: title,
            category: "hackathon".to_string(),
            lat,
            lng,
            description: if desc.is_empty() { None } else { Some(desc) },
            address: Some(anchor_display_name(place)),
            status: crate::db::opt_text(&row, "status"),
            is_verified: false,
            target_amount: None,
            current_amount: None,
            points: None,
            feature_link: feature_link_for("hackathon").to_string(),
        });
    }

    Ok(pins)
}

// ---------------------------------------------------------------------------
// Stats
// ---------------------------------------------------------------------------

/// `GET /map/stats` — the map statistics (category counts).
///
/// Counts are derived from the **same** rows `/map/pois` returns, so
/// `stats.categories[x]` always equals the number of `x` pins on the map. The
/// old implementation ran an independent SQL aggregate with a `dup` CTE that
/// double-subtracted (school 415 vs 833) — never bring that back.
pub async fn get_stats(
    State(pool): State<DbPool>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let pois = list_all_pois(pool.clone()).await;

    let mut counts: std::collections::HashMap<&'static str, i64> =
        std::collections::HashMap::new();
    for poi in &pois {
        if let Some(category) = poi.get("category").and_then(|v| v.as_str()) {
            // Every produced row is a pin the map draws, so it must be counted —
            // including a `map_points.type_id` outside 1..=11 (rendered with the
            // default pin theme). Bucket those under `other` so `total` can never
            // disagree with the number of items `/map/pois` returns.
            let key = match category {
                "university" => "university",
                "school" => "school",
                "library" => "library",
                "bookstore" => "bookstore",
                "lab" => "lab",
                "wifi" => "wifi",
                "green" => "green",
                "cafe" => "cafe",
                "restaurant" => "restaurant",
                "market" => "market",
                "convenience" => "convenience",
                _ => "other",
            };
            *counts.entry(key).or_insert(0) += 1;
        }
    }
    let cat = |key: &str| -> i64 { counts.get(key).copied().unwrap_or(0) };
    let total: i64 = counts.values().sum();

    // job/hackathon are **nationwide** feeds (not province POIs), served by
    // `/map/featured-pins`, so they are reported under `extra` and never added to
    // `total`. Counting them here must reuse `collect_news_pins` — the same
    // anchor + spiral code the map draws with. A plain `SELECT COUNT(*) FROM jobs`
    // said 96 while only 26 pins were drawn (the other 70 name no place in the
    // province), which is the same drift class as `stats.categories` had.
    let full = BaylonBounds {
        min_lat: Some(-90.0),
        max_lat: Some(90.0),
        min_lng: Some(-180.0),
        max_lng: Some(180.0),
    };
    let extra = match collect_news_pins(&pool, full).await {
        Ok(news_pins) => {
            let mut jobs = 0i64;
            let mut hackathons = 0i64;
            for pin in &news_pins {
                match pin.category.as_str() {
                    "job" => jobs += 1,
                    "hackathon" => hackathons += 1,
                    _ => {}
                }
            }
            serde_json::json!({ "job": jobs, "hackathon": hackathons })
        }
        // A drifted table must not take the whole endpoint down (§41).
        Err(e) => {
            tracing::warn!("map stats: news pin counts unavailable: {}", e);
            serde_json::json!({ "job": 0, "hackathon": 0 })
        }
    };

    Ok(Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
        "total": total,
        "categories": {
            "university": cat("university"),
            "school": cat("school"),
            "library": cat("library"),
            "bookstore": cat("bookstore"),
            "lab": cat("lab"),
            "wifi": cat("wifi"),
            "green": cat("green"),
            "cafe": cat("cafe"),
            "restaurant": cat("restaurant"),
            "market": cat("market"),
            "convenience": cat("convenience"),
            "other": cat("other"),
        },
        "extra": extra,
    }))))
}

/// `GET /map/gap-forecast` — the educational gap forecast (proxy into the
/// ai-service `/api/ai/forecast/gaps`).
pub async fn gap_forecast(
    Query(q): Query<GapForecastQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let steps = q
        .steps
        .as_deref()
        .and_then(|s| s.parse::<i64>().ok())
        .unwrap_or(3)
        .max(1)
        .min(10);
    let region = q.region.as_ref().map(|s| s.trim().to_string());

    let result = proxy_to_ai_service(
        "/api/ai/forecast/gaps",
        serde_json::json!({
            "region": region,
            "steps_ahead": steps,
        }),
    ).await?;

    Ok(Json(ApiResponse::<serde_json::Value>::ok(result)))
}

/// `GET /map/resource-optimization` — the AI resource optimisation (demand +
/// candidate POIs, pushed to `/api/ai/resource/optimize`).
pub async fn resource_optimization(
    Query(q): Query<ResourceOptQuery>,
    State(pool): State<DbPool>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let budget = q.budget.as_ref().and_then(|v| v.parse::<i64>().ok()).unwrap_or(30_000_000);
    let center_lat = q.center_lat.as_ref().and_then(|v| v.parse::<f64>().ok()).unwrap_or(10.9567);
    let center_lng = q.center_lng.as_ref().and_then(|v| v.parse::<f64>().ok()).unwrap_or(107.1825);
    let region_radius_km = q
        .region_radius_km
        .as_ref()
        .and_then(|v| v.parse::<f64>().ok())
        .unwrap_or(10.0);
    let coverage_radius_km = q.coverage_radius_km.as_ref().and_then(|v| v.parse::<f64>().ok());

    // The POIs are the demand side (weighted by rating) and the candidate
    // locations side (facility type).
    let pois = list_all_pois(pool).await;
    let demand_points = pois.iter().map(|p| {
        serde_json::json!({
            "lat": p.get("lat"),
            "lng": p.get("lng"),
            "name": p.get("name"),
            "address": p.get("address"),
            "weight": p.get("rating_avg").and_then(|r| r.as_f64()).map(|r| (r * 20.0).max(10.0) as i64),
        })
    }).collect::<Vec<_>>();

    let candidate_locations = pois.iter().map(|p| {
        let ftype = match p.get("category").and_then(|c| c.as_str()) {
            Some("wifi") => "wifi",
            Some("lab") | Some("stem") | Some("school") | Some("university") => "computer",
            Some("library") => "library",
            Some("green") | Some("park") => "study_space",
            _ => "study_space",
        };
        serde_json::json!({
            "lat": p.get("lat"),
            "lng": p.get("lng"),
            "name": p.get("name"),
            "facility_type": ftype,
            "address": p.get("address"),
            "description": p.get("description"),
        })
    }).collect::<Vec<_>>();

    let mut body = serde_json::json!({
        "budget": budget,
        "center": {
            "lat": center_lat,
            "lng": center_lng,
        },
        "region_radius_km": region_radius_km,
        "demand_points": demand_points,
        "candidate_locations": candidate_locations,
    });
    if let Some(r) = coverage_radius_km {
        body["coverage_radius_km"] = serde_json::json!(r);
    }

    let result = proxy_to_ai_service("/api/ai/resource/optimize", body).await?;

    Ok(Json(ApiResponse::<serde_json::Value>::ok(result)))
}

// ---------------------------------------------------------------------------
// Routing (`/map/routing/*`)
// ---------------------------------------------------------------------------

/// `GET /map/routing/route` — OSRM/ORS multi-source routing + flood+traffic
/// overlays.
pub async fn get_route(
    Query(q): Query<RouteQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let lng1 = q.lng1.parse::<f64>().map_err(|_| AppError::BadRequest("Invalid coordinates. All lng/lat must be valid numbers.".to_string()))?;
    let lat1 = q.lat1.parse::<f64>().map_err(|_| AppError::BadRequest("Invalid coordinates. All lng/lat must be valid numbers.".to_string()))?;
    let lng2 = q.lng2.parse::<f64>().map_err(|_| AppError::BadRequest("Invalid coordinates. All lng/lat must be valid numbers.".to_string()))?;
    let lat2 = q.lat2.parse::<f64>().map_err(|_| AppError::BadRequest("Invalid coordinates. All lng/lat must be valid numbers.".to_string()))?;

    let route = route_impl(lng1, lat1, lng2, lat2).await?;
    Ok(Json(ApiResponse::<serde_json::Value>::ok(route)))
}

/// `GET /map/routing/nearest` — the nearest road for a point.
pub async fn get_nearest_road(
    Query(q): Query<NearestRoadQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let lng = q.lng.parse::<f64>().map_err(|_| AppError::BadRequest("Invalid coordinates".to_string()))?;
    let lat = q.lat.parse::<f64>().map_err(|_| AppError::BadRequest("Invalid coordinates".to_string()))?;

    // Nearest road (degraded: static fallback — the old backend proxied
    // the routing service; the point itself is the fallback when it is
    // unreachable)
    let road = serde_json::json!({
        "road": "Đường lân cận",
        "lat": lat,
        "lng": lng,
        "distance_m": 0.0,
    });

    Ok(Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
        "road": road,
    }))))
}

/// `GET /map/routing/table` — the distance table (OSRM matrix).
pub async fn get_distance_table(
    Query(q): Query<DistanceTableQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let src = coordinates_from_semicolon(&q.sources);
    let dst = coordinates_from_semicolon(&q.destinations);

    Ok(Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
        "sources": src,
        "destinations": dst,
        "durations": Vec::<serde_json::Value>::new(),
        "distances": Vec::<serde_json::Value>::new(),
    }))))
}

/// `GET /map/routing/flood-zones` — the currently active flood zones. The real
/// `flood_zones` table is snake_case (`risk_level`, `created_at`, `updated_at`)
/// with no `start_date`/`end_date`/`is_active` column, so the zones are passed
/// through as they are.
pub async fn get_flood_zones(
    State(pool): State<DbPool>,
    Query(_q): Query<FloodZonesQuery>,
) -> Result<Json<ApiResponse<Vec<serde_json::Value>>>, AppError> {
    let zones = crate::db::query(DB_SELECT_FLOOD_ZONES)
        .fetch_all(pool.db())
        .await
        .map_err(AppError::from)?;

    let result = zones.iter().map(|z| {
        serde_json::json!({
            "id": crate::db::text(&z, "id"),
            "name": crate::db::text(&z, "name"),
            "riskLevel": crate::db::text(&z, "risk_level"),
            "coordinates": crate::db::opt_text(&z, "coordinates"),
            "metadata": crate::db::json(&z, "metadata"),
        })
    }).collect::<Vec<serde_json::Value>>();

    Ok(Json(ApiResponse::<Vec<serde_json::Value>>::ok(result)))
}

/// `GET /map/routing/traffic-segments` — the sagges của các tuyến đường (the
/// old backend reflected `analyzeRouteTraffic` on demand; it returns an empty
/// list on this stack, the route is scored on the flood zones instead).
pub async fn traffic_segments(
    Query(q): Query<TrafficSegmentsQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let bounds = q.bounds.as_deref().unwrap_or("toàn quốc");
    Ok(Json(ApiResponse::<serde_json::Value>::ok(serde_json::json!({
        "provider": "osrm",
        "bounds": bounds,
        "total": 0,
        "segments": Vec::<serde_json::Value>::new(),
    }))))
}

// ---------------------------------------------------------------------------
// AI-backed map purposes
// ---------------------------------------------------------------------------

/// `POST /map/ai-analysis` — the geo-density analysis via the ai-service
/// (`/api/ai/geo/analyze`).
pub async fn ai_analysis(
    State(pool): State<DbPool>,
    user: Option<Extension<AuthUser>>,
    Json(form): Json<AiAnalysisForm>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let _user = authenticated_user(user)?;
    if form.query.trim().is_empty() {
        return Err(AppError::BadRequest("Query string is required for AI analysis".to_string()));
    }

    let has_bounds = form.min_lat.is_some()
        || form.max_lat.is_some()
        || form.min_lng.is_some()
        || form.max_lng.is_some();

    let items = if has_bounds {
        let bounds = BaylonBounds {
            min_lat: form.min_lat,
            max_lat: form.max_lat,
            min_lng: form.min_lng,
            max_lng: form.max_lng,
        };
        let body = list_pois(pool.clone(), None, bounds).await?;
        body.0
            .data
            .get("items")
            .and_then(|v| v.as_array())
            .cloned()
            .unwrap_or_default()
    } else {
        list_all_pois(pool.clone()).await
    };

    let points: Vec<serde_json::Value> = items
        .iter()
        .filter_map(|p| {
            let lat = p.get("lat").and_then(|v| v.as_f64())?;
            let lng = p.get("lng").and_then(|v| v.as_f64())?;
            if !(-90.0..=90.0).contains(&lat) || !(-180.0..=180.0).contains(&lng) {
                return None;
            }
            if lat == 0.0 && lng == 0.0 {
                return None;
            }
            Some(serde_json::json!({
                "name": p.get("name").cloned().unwrap_or(serde_json::Value::Null),
                "category": p.get("category").cloned().unwrap_or(serde_json::Value::Null),
                "lat": lat,
                "lng": lng,
            }))
        })
        .take(800)
        .collect();

    let result = proxy_to_ai_service(
        "/api/ai/geo/analyze",
        serde_json::json!({
            "city": form.query,
            "context": form.context,
            "points": points,
        }),
    ).await?;

    Ok(Json(ApiResponse::<serde_json::Value>::ok(result)))
}

/// `GET /map/climate-risk` — climate risk heatmap (proxy + static fallback).
pub async fn get_climate_risk(
    Query(q): Query<ClimateRiskQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let lat = q.lat.as_ref().and_then(|v| v.parse::<f64>().ok());
    let lng = q.lng.as_ref().and_then(|v| v.parse::<f64>().ok());
    let radius_km = q.radius_km.as_ref().and_then(|v| v.parse::<f64>().ok());
    let date = q.date.as_ref().cloned().unwrap_or_default();

    let body = serde_json::json!({
        "min_lat": q.min_lat.as_ref().and_then(|v| v.parse::<f64>().ok()),
        "max_lat": q.max_lat.as_ref().and_then(|v| v.parse::<f64>().ok()),
        "min_lng": q.min_lng.as_ref().and_then(|v| v.parse::<f64>().ok()),
        "max_lng": q.max_lng.as_ref().and_then(|v| v.parse::<f64>().ok()),
        "lat": lat,
        "lng": lng,
        "radius_km": radius_km.unwrap_or(15.0),
        "date": if date.is_empty() { None } else { Some(date) },
    });

    let heatmap = proxy_to_ai_service("/api/ai/climate/risk", body).await?;
    Ok(Json(ApiResponse::<serde_json::Value>::ok(heatmap)))
}

/// `POST /map/climate/alternatives` — safe alternatives for a location.
pub async fn post_climate_alternatives(
    Json(form): Json<ClimateAlternativesForm>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let body = serde_json::json!({
        "lat": form.lat.unwrap_or(10.9525),
        "lng": form.lng.unwrap_or(106.8778),
        "min_lat": form.min_lat,
        "max_lat": form.max_lat,
        "min_lng": form.min_lng,
        "max_lng": form.max_lng,
        "radius_km": form.radius_km.unwrap_or(10.0),
        "category": form.category,
    });

    let result = proxy_to_ai_service("/api/ai/climate/alternatives", body).await?;
    Ok(Json(ApiResponse::<serde_json::Value>::ok(result)))
}

// ---------------------------------------------------------------------------
// Data gaps + survey
// ---------------------------------------------------------------------------

/// `GET /map/data-gaps` — data gap analysis (proxy into
/// `/api/ai/data/gaps`).
pub async fn get_data_gaps(
    State(pool): State<DbPool>,
    Query(q): Query<DataGapsQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let grid_size = q.grid_size_km.as_ref().and_then(|v| v.parse::<f64>().ok()).unwrap_or(1.0);
    let top_n = q.top_n.as_ref().and_then(|v| v.parse::<i64>().ok()).unwrap_or(50).max(1).min(500);

    let min_lat = q.min_lat.as_ref().and_then(|v| v.parse::<f64>().ok());
    let max_lat = q.max_lat.as_ref().and_then(|v| v.parse::<f64>().ok());
    let min_lng = q.min_lng.as_ref().and_then(|v| v.parse::<f64>().ok());
    let max_lng = q.max_lng.as_ref().and_then(|v| v.parse::<f64>().ok());

    let bounds = match (min_lat, max_lat, min_lng, max_lng) {
        (Some(a), Some(b), Some(c), Some(d)) => Some(serde_json::json!({
            "minLat": a,
            "maxLat": b,
            "minLng": c,
            "maxLng": d,
        })),
        _ => None,
    };

    let cats = q.categories.as_ref().map(|v| v.split(',').filter(|s| !s.is_empty()).map(|s| s.to_string()).collect::<Vec<String>>());

    let mut points = list_all_pois(pool).await;
    points.truncate(2000);

    let result = proxy_to_ai_service(
        "/api/ai/data/gaps",
        serde_json::json!({
            "grid_size_km": grid_size,
            "top_n": top_n,
            "bounds": bounds,
            "categories": cats,
            "points": points,
        }),
    ).await?;

    Ok(Json(ApiResponse::<serde_json::Value>::ok(result)))
}

/// `GET /map/survey/priorities` — the active-learning prioritisation.
pub async fn get_survey_priorities(
    State(pool): State<DbPool>,
    Query(q): Query<SurveyQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let params = survey_params(&q, pool).await;
    let result = proxy_to_ai_service(
        "/api/ai/survey/priorities",
        params,
    ).await?;
    Ok(Json(ApiResponse::<serde_json::Value>::ok(result)))
}

/// `GET /map/survey/next` — the next best survey point.
pub async fn get_survey_next(
    State(pool): State<DbPool>,
    Query(q): Query<SurveyQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    let params = survey_params(&q, pool).await;
    let result = proxy_to_ai_service(
        "/api/ai/survey/next",
        params,
    ).await?;
    Ok(Json(ApiResponse::<serde_json::Value>::ok(result)))
}

// ---------------------------------------------------------------------------
// NL search
// ---------------------------------------------------------------------------

/// `GET /map/nl-search` — natural-language geographic search (proxy into
/// the ai-service talk2map `/api/ai/map/query`).
pub async fn nl_search(
    Query(q): Query<NlSearchQuery>,
) -> Result<Json<ApiResponse<serde_json::Value>>, AppError> {
    if q.q.trim().is_empty() {
        return Err(AppError::BadRequest("Query parameter \"q\" is required".to_string()));
    }
    let limit = q.limit.as_ref().and_then(|v| v.parse::<i64>().ok()).unwrap_or(20);

    let result = proxy_to_ai_service(
        "/api/ai/map/query",
        serde_json::json!({ "q": q.q.trim(), "limit": limit }),
    ).await?;

    Ok(Json(ApiResponse::<serde_json::Value>::ok(result)))
}

// ---------------------------------------------------------------------------
// helpers
// ---------------------------------------------------------------------------

fn category_to_location_ids(category: Option<&str>) -> Option<&'static [i32]> {
    match category {
        Some("university") => Some(&[1]),
        Some("school") => Some(&[2]),
        Some("library") => Some(&[3]),
        Some("bookstore") => Some(&[4]),
        Some("lab") => Some(&[5]),
        Some("wifi") => Some(&[6]),
        Some("green") | Some("park") => Some(&[7]),
        Some("cafe") => Some(&[8]),
        Some("restaurant") => Some(&[10]),
        _ => None,
    }
}

/// Các giá trị `locations.description` (kiểu OSM) ánh xạ về `category`.
///
/// `locations` crawl từ OSM phần lớn có `category_id` NULL và chỉ có
/// `description` thô (`school`, `wifi_park`, …); nhánh lọc category trước đây
/// chỉ đọc `category_id` nên trả thiếu ghim so với danh sách đầy đủ (§44).
/// Danh sách phải khớp 1-1 với `os_location_category`; hàm đó nhận mọi chuỗi
/// bắt đầu bằng `wifi` (`_ if raw.starts_with("wifi")`) nên các biến thể
/// `wifi_*` phải có mặt ở đây.
fn location_description_aliases(category: &str) -> Vec<String> {
    let cats: &[&str] = match category {
        "school" => &["school", "language_school", "driving_school", "college", "kindergarten"],
        // `map_points` legacy rows use `college` for a university, while OSM
        // `locations` use `university`.
        "university" => &["university", "college"],
        "library" => &["library"],
        "bookstore" => &["bookstore", "books"],
        "lab" => &["lab", "laboratory"],
        "wifi" => &[
            "wifi", "wifi_park", "wifi_library", "wifi_cafe", "wifi_mall",
            "wifi_transport", "wifi_health", "wifi_industrial", "wifi_residential",
            "wifi_community", "wifi_education", "wifi_provincial_library", "wifi_hotspot",
        ],
        "green" | "park" => &["park", "garden", "playground", "green"],
        "cafe" => &["cafe", "coffee"],
        "restaurant" => &["restaurant", "fast_food", "food_court"],
        "market" => &["marketplace", "supermarket", "market"],
        "convenience" => &["convenience", "mall"],
        _ => &[],
    };
    cats.iter().map(|s| s.to_string()).collect()
}

fn category_to_type_id(category: Option<&str>) -> Option<i64> {
    match category {
        Some("university") => Some(1),
        Some("school") => Some(2),
        Some("library") => Some(3),
        Some("bookstore") => Some(4),
        Some("lab") => Some(5),
        Some("wifi") => Some(6),
        Some("green") | Some("park") => Some(7),
        Some("cafe") => Some(8),
        Some("restaurant") => Some(9),
        Some("market") => Some(10),
        Some("convenience") => Some(11),
        _ => None,
    }
}

fn type_id_to_category(type_id: i64) -> String {
    match type_id as i64 {
        1 => "university".to_string(),
        2 => "school".to_string(),
        3 => "library".to_string(),
        4 => "bookstore".to_string(),
        5 => "lab".to_string(),
        6 => "wifi".to_string(),
        7 => "green".to_string(),
        8 => "cafe".to_string(),
        9 => "restaurant".to_string(),
        10 => "market".to_string(),
        11 => "convenience".to_string(),
        _ => "other".to_string(),
    }
}


/// Server-side POI dedupe (mirrors the old `deduplicatePois`).
fn deduplicate_pois(rows: Vec<serde_json::Value>) -> Vec<serde_json::Value> {
    // Spatial bucket (0.01° ≈ 1.1 km) so each row is only compared against its
    // own cell + the 8 neighbours. The naive all-pairs loop is O(n²) and made
    // `/map/pois` take ~20 s on the 3000+ crawled locations.
    let mut unique: Vec<serde_json::Value> = Vec::new();
    let mut buckets: std::collections::HashMap<(i64, i64), Vec<usize>> =
        std::collections::HashMap::new();

    for row in rows {
        let lat = row.get("lat").and_then(|v| v.as_f64()).unwrap_or(0.0);
        let lng = row.get("lng").and_then(|v| v.as_f64()).unwrap_or(0.0);
        let name = row.get("name").and_then(|v| v.as_str()).unwrap_or("").to_string();

        let cx = (lng / 0.01).floor() as i64;
        let cy = (lat / 0.01).floor() as i64;

        let mut is_dup = false;
        'outer: for dy in -1..=1 {
            for dx in -1..=1 {
                let key = (cx + dx, cy + dy);
                if let Some(indices) = buckets.get(&key) {
                    for &idx in indices {
                        let existing = &unique[idx];
                        let ex_lat = existing.get("lat").and_then(|v| v.as_f64()).unwrap_or(0.0);
                        let ex_lng = existing.get("lng").and_then(|v| v.as_f64()).unwrap_or(0.0);
                        let ex_name = existing.get("name").and_then(|v| v.as_str()).unwrap_or("");
                        if haversine_latlng(ex_lat, ex_lng, lat, lng) < 200.0
                            && name_similarity_simple(ex_name, &name) >= 0.8
                        {
                            is_dup = true;
                            break 'outer;
                        }
                    }
                }
            }
        }

        if !is_dup {
            buckets.entry((cx, cy)).or_default().push(unique.len());
            unique.push(row);
        }
    }
    unique
}

fn haversine_latlng(lat1: f64, lng1: f64, lat2: f64, lng2: f64) -> f64 {
    let r = 6371000.0;
    let dlat = (lat2 - lat1) * std::f64::consts::PI / 180.0;
    let dlng = (lng2 - lng1) * std::f64::consts::PI / 180.0;
    let a = (dlat / 2.0).sin() * (dlat / 2.0).sin()
        + (lat1 * std::f64::consts::PI / 180.0).cos() * (lat2 * std::f64::consts::PI / 180.0).cos()
        * (dlng / 2.0).sin() * (dlng / 2.0).sin();
    2.0 * r * a.sqrt().atan2((1.0 - a).sqrt())
}

fn name_similarity_simple(a: &str, b: &str) -> f64 {
    let sa = a.to_lowercase().trim().to_string();
    let sb = b.to_lowercase().trim().to_string();
    if sa == sb {
        return 1.0;
    }
    if sa.is_empty() || sb.is_empty() {
        return 0.0;
    }
    let longer = if sa.len() > sb.len() { sa.clone() } else { sb.clone() };
    let shorter = if sa.len() > sb.len() { sb.clone() } else { sa.clone() };
    if longer.len() == 0 {
        return 1.0;
    }
    let edit_dist = levenshtein_simple(&longer, &shorter);
    (longer.len() as f64 - edit_dist as f64) / longer.len() as f64
}

fn levenshtein_simple(a: &str, b: &str) -> usize {
    let a_bytes = a.as_bytes();
    let b_bytes = b.as_bytes();
    let n = a_bytes.len();
    let m = b_bytes.len();
    let mut matrix = vec![vec![0usize; m + 1]; n + 1];
    for i in 0..=n {
        matrix[i][0] = i;
    }
    for j in 0..=m {
        matrix[0][j] = j;
    }
    for i in 1..=n {
        for j in 1..=m {
            let cost = if a_bytes[i - 1] == b_bytes[j - 1] { 0 } else { 1 };
            matrix[i][j] = (matrix[i - 1][j] + 1)
                .min(matrix[i][j - 1] + 1)
                .min(matrix[i - 1][j - 1] + cost);
        }
    }
    matrix[n][m]
}

/// Routing result (OSRM/ORS multi-provider, the haversine straight line is
/// the fallback when no router is reachable).
async fn route_impl(lng1: f64, lat1: f64, lng2: f64, lat2: f64) -> Result<serde_json::Value, AppError> {
    // 1. The in-container `osrm-routed` (port 5000) — raw GeoJSON route.
    let url = format!(
        "/route/v1/driving/{};{}?overview=simplified&steps=true",
        format!("{},{}", lng1, lat1),
        format!("{},{}", lng2, lat2),
    );
    match proxy_get_routing(&url).await {
        Ok(route) => return Ok(route),
        Err(e) => tracing::warn!("routing (osrm) failed: {e}"),
    }

    // 2. No router serving the coordinates: the haversine line.
    //
    // Trả **cùng shape** với OSRM (`distance` mét + `duration` giây +
    // `distance_km`) và đánh dấu `estimated: true`. Trước đây nhánh này chỉ có
    // `distance_km`, nên FE đọc `route.distance` / `route.duration` ra
    // `undefined` → panel Chỉ đường hiện "NaN km" và "NaN NaN phút".
    let km = haversine_km(lat1, lng1, lat2, lng2);
    // 30 km/h là tốc độ đô thị hợp lý cho tuyến đường chim bay; ghi rõ là ước tính.
    let seconds = (km / 30.0 * 3600.0).round();
    Ok(serde_json::json!({
        "code": "Ok",
        "routes": serde_json::json!([
            {
                "geometry": format!(
                    "LineFeature({},{},{},{})",
                    lng1, lat1, lng2, lat2
                ),
                "legs": Vec::<serde_json::Value>::new(),
                "distance": km * 1000.0,
                "duration": seconds,
                "distance_km": km,
                "estimated": true,
            }
        ]),
        "waypoints": Vec::<serde_json::Value>::new(),
    }))
}

/// Haversine distance in km (the meters version lies below).
fn haversine_km(lat1: f64, lng1: f64, lat2: f64, lng2: f64) -> f64 {
    haversine_latlng(lat1, lng1, lat2, lng2) / 1000.0
}

/// The `location`/`coordinates` column (`ST_AsText`, e.g. `POINT(106.67 21.02)`).
fn lat_of_point(location: Option<&str>) -> f64 {
    parse_ewkt_point(location).map_or(0.0, |(_, lat)| lat)
}

fn lng_of_point(location: Option<&str>) -> f64 {
    parse_ewkt_point(location).map_or(0.0, |(lng, _)| lng)
}

/// True for rows the old crawler synthesised instead of extracting a real name:
/// `"{category} tại 10.9300,106.8300"` (regex coordinate fallback) or the
/// Tavily answer pseudo-result (`"AI trả lời: ..."`). Those pin a placeholder
/// at possibly-wrong coordinates, so they must never reach the map.
fn is_synthetic_poi_name(name: &str) -> bool {
    let lowered = name.trim().to_lowercase();
    if lowered.chars().count() < 3 {
        return true;
    }
    if lowered.starts_with("ai trả lời") {
        return true;
    }
    if let Some(idx) = lowered.find(" tại ") {
        let tail = lowered[idx + 5..].trim();
        let parts: Vec<&str> = tail.split(',').collect();
        if parts.len() == 2
            && parts[0].trim().parse::<f64>().is_ok()
            && parts[1].trim().parse::<f64>().is_ok()
        {
            return true;
        }
    }
    false
}

/// Point of interest from `map_points` (geometry in `location`.)
fn map_point_to_poi_row(row: &sqlx::postgres::PgRow) -> serde_json::Value {
    let location = crate::db::opt_text(&row, "location");
    let description = crate::db::opt_text(&row, "description");
    serde_json::json!({
        "id": crate::db::text(&row, "id"),
        "name": crate::db::text(&row, "name"),
        "category": type_id_to_category(crate::db::int(&row, "type_id")),
        "lat": lat_of_point(location.as_deref()),
        "lng": lng_of_point(location.as_deref()),
        "address": crate::db::opt_text(&row, "address"),
        "description": clean_poi_description(description.as_deref()),
        "rating_avg": crate::db::opt_num(&row, "rating_avg"),
        "rating_count": crate::db::opt_int(&row, "rating_count"),
        "status": crate::db::opt_text(&row, "status"),
        "verified": crate::db::opt_flag(&row, "verified"),
        "photos": photos_of(row),
        "source_url": crate::db::opt_text(&row, "source_url"),
    })
}

/// Point of interest from `locations` (geometry in `coordinates`.) Returns
/// `None` when the row falls outside the map taxonomy (the crawled OSM feed
/// also carries hotels, bars, hairdressers, ... which are not study places).
/// §44: `location_categories` production dùng nhiều tên không khớp taxonomy
/// frontend. Ánh xạ mọi biến thể về một trong các category mà bản đồ hiểu:
/// university | school | library | bookstore | lab | wifi | green | cafe |
/// restaurant | market | convenience.
fn normalize_poi_category(raw: &str) -> String {
    let key = raw.trim().to_lowercase();
    match key.as_str() {
        "university" | "college" | "cao_dang" | "dai_hoc" => "university",
        "school" | "high_school" | "secondary_school" | "primary_school"
        | "kindergarten" | "language_school" | "driving_school" | "truong" => "school",
        "library" | "thu_vien" => "library",
        "bookstore" | "books" | "nha_sach" => "bookstore",
        "lab" | "laboratory" | "stem" | "phong_lab" => "lab",
        "wifi" | "wifi_hotspot" | "wifi_park" | "wifi_library" | "wifi_cafe"
        | "wifi_mall" | "wifi_transport" | "wifi_health" | "wifi_industrial"
        | "wifi_residential" | "wifi_community" | "wifi_education"
        | "wifi_provincial_library" => "wifi",
        "green" | "park" | "garden" | "playground" | "khong_gian_xanh" => "green",
        "cafe" | "coffee" | "ca_phe" => "cafe",
        "restaurant" | "fast_food" | "food_court" | "nha_hang" => "restaurant",
        "market" | "market_poi" | "marketplace" | "supermarket" | "cho" => "market",
        "convenience" | "mall" | "shop" | "tien_dich_vu" => "convenience",
        // `study_space` là nơi học (thư viện/cafe yên tĩnh) → hiển thị như cafe/study
        "study_space" | "learning_space" | "noi_hoc" => "cafe",
        other => other,
    }
    .to_string()
}

fn location_to_poi_row(row: &sqlx::postgres::PgRow) -> Option<serde_json::Value> {
    let location = crate::db::opt_text(&row, "coordinates");
    let description = crate::db::opt_text(&row, "description");
    let raw_category = crate::db::opt_text(&row, "category_name")
        .or_else(|| os_location_category(description.as_deref()))?;
    // §44: `location_categories` trên production có tên riêng (`wifi_hotspot`,
    // `study_space`…) không nằm trong taxonomy frontend; chuẩn hoá về bộ giá trị
    // mà legend + icon hiểu được, nếu không ghim rơi về icon mặc định.
    let category = normalize_poi_category(&raw_category);
    Some(serde_json::json!({
        "id": crate::db::text(&row, "id"),
        "name": crate::db::text(&row, "name"),
        "category": category,
        "lat": lat_of_point(location.as_deref()),
        "lng": lng_of_point(location.as_deref()),
        "address": crate::db::opt_text(&row, "address"),
        "description": clean_poi_description(description.as_deref()),
        "rating_avg": crate::db::opt_num(&row, "rating_avg"),
        "rating_count": crate::db::opt_int(&row, "rating_count"),
        "status": crate::db::opt_text(&row, "status"),
        "verified": crate::db::opt_flag(&row, "is_verified"),
        "photos": photos_of(row),
        "source_url": crate::db::opt_text(&row, "source_url"),
    }))
}

/// Rút mô tả POI về **một câu đọc được** cho popup bản đồ.
///
/// Dữ liệu cũ trong `map_points`/`locations` được crawler sinh với hai tạp chất:
/// dòng "Nguồn chính thức: <url> · Kiểm chứng: <ngày>" (nguồn đã có ở
/// `source_url`, popup đã có link riêng) và danh sách tag OSM thô
/// ("món: coffee_shop, regional, bubble_tea"). Trong popup 420px chúng chiếm
/// 4-5 dòng, đẩy phần "Tiện ích xung quanh" ra khỏi khung (ảnh 2026-12-09).
/// Cắt ở tầng đọc để dữ liệu đã seed cũng sạch, không cần chạy lại crawler.
fn clean_poi_description(raw: Option<&str>) -> Option<String> {
    let text = raw?.trim();
    if text.is_empty() {
        return None;
    }
    // Tách theo cả '·' và '—': dữ liệu cũ nối "Quán/cafe có wifi — internet: …".
    // Cắt phần nguồn **trước** khi tách: dữ liệu cũ nối bằng dấu cách
    // ("… ghi nhận trên OpenStreetMap Nguồn chính thức: https://…"), không có
    // `·` phía trước, nên chỉ lọc theo chunk sẽ bỏ sót toàn bộ 587 dòng.
    let cut = text
        .find("Nguồn chính thức:")
        .or_else(|| text.find("nguồn chính thức:"))
        .map(|idx| &text[..idx])
        .unwrap_or(text)
        .trim();
    let mut kept: Vec<String> = Vec::new();
    let mut says_wifi = cut.to_lowercase().contains("wifi");
    for chunk in cut.split(['·', '—']) {
        let mut piece = chunk.trim();
        if piece.is_empty() {
            continue;
        }
        let mut lower = piece.to_lowercase();
        // Nguồn + ngày kiểm chứng: đã hiển thị dưới dạng link riêng.
        if lower.starts_with("nguồn chính thức") || lower.contains("kiểm chứng:") {
            continue;
        }
        // Tag cuisine OSM thô (mã tiếng Anh có dấu gạch dưới) không đọc được.
        if lower.starts_with("món:") && piece.contains('_') {
            continue;
        }
        // Bỏ tiền tố kỹ thuật, và bỏ thuộc tính internet nếu phần trước đã nói wifi.
        if let Some(rest) = piece.strip_prefix("internet: ").or_else(|| piece.strip_prefix("internet:")) {
            if says_wifi {
                continue;
            }
            piece = rest.trim();
            lower = piece.to_lowercase();
        }
        // Khử trùng lặp (ví dụ "wifi không dây" xuất hiện hai lần).
        if kept.iter().any(|k| k.to_lowercase() == lower) {
            continue;
        }
        if lower.contains("wifi") {
            says_wifi = true;
        }
        kept.push(piece.to_string());
        if kept.len() == 3 {
            break;
        }
    }
    let joined = kept.join(" · ");
    let cleaned = joined.trim().to_string();
    if cleaned.is_empty() {
        None
    } else {
        Some(cleaned)
    }
}

/// `photos` is jsonb (an array of URLs). Rows without it return `[]` so the
/// frontend never has to null-check before rendering an image slot.
fn photos_of(row: &sqlx::postgres::PgRow) -> serde_json::Value {
    crate::db::opt_text(row, "photos")
        .and_then(|s| serde_json::from_str::<serde_json::Value>(&s).ok())
        .filter(|v| v.is_array())
        .unwrap_or_else(|| serde_json::json!([]))
}

/// The crawled `locations.description` column stores the raw OSM type
/// (`school`, `university`, `cafe`, `wifi_park`, `hotel`, ...). Map it onto
/// the app's map taxonomy; `None` = not a place the map should render.
fn os_location_category(description: Option<&str>) -> Option<String> {
    let raw = description?.trim().to_lowercase();
    if raw.is_empty() {
        return None;
    }
    let mapped = match raw.as_str() {
        "school" | "language_school" | "driving_school" | "college" | "kindergarten" => "school",
        "university" => "university",
        "library" => "library",
        "bookstore" | "books" => "bookstore",
        "cafe" | "coffee" => "cafe",
        "restaurant" | "fast_food" | "food_court" => "restaurant",
        "park" | "garden" | "playground" => "green",
        "marketplace" | "supermarket" | "market" => "market",
        "convenience" | "mall" => "convenience",
        "lab" | "laboratory" => "lab",
        _ if raw.starts_with("wifi") => "wifi",
        _ => return None,
    };
    Some(mapped.to_string())
}

/// `coordinates;lng,lat;...` — the distance-table coordinate list
fn coordinates_from_semicolon(value: &str) -> Vec<serde_json::Value> {
    value.split(';').map(|s| {
        let parts: Vec<&str> = s.split(',').collect();
        serde_json::json!({
            "lng": parts.get(0).and_then(|v| v.parse::<f64>().ok()).unwrap_or(0.0),
            "lat": parts.get(1).and_then(|v| v.parse::<f64>().ok()).unwrap_or(0.0),
        })
    }).collect()
}

/// Survey params — merges optional params from the query.
async fn survey_params(q: &SurveyQuery, pool: DbPool) -> serde_json::Value {
    let parsed = SurveyParsed::from(q);
    let mut points = list_all_pois(pool).await;
    points.truncate(2000);
    parsed.into_body(points)
}

struct SurveyParsed {
    current_location: Option<serde_json::Value>,
    bbox: Option<serde_json::Value>,
    grid_size_km: Option<f64>,
    top_n: Option<i64>,
    survey_time_hours: Option<f64>,
    surveyor_speed_kmh: Option<f64>,
    influence_radius_km: Option<f64>,
    spatial_weight: Option<f64>,
}

impl From<&SurveyQuery> for SurveyParsed {
    fn from(q: &SurveyQuery) -> Self {
        let num = |v: &Option<String>| v.as_ref().and_then(|s| s.parse::<f64>().ok());
        let current_lat = num(&q.current_lat);
        let current_lng = num(&q.current_lng);
        let (min_lat, max_lat) = (num(&q.min_lat), num(&q.max_lat));
        let (min_lng, max_lng) = (num(&q.min_lng), num(&q.max_lng));

        let current_location = match (current_lat, current_lng) {
            (Some(lat), Some(lng)) => Some(serde_json::json!({ "lat": lat, "lng": lng })),
            _ => None,
        };
        let bbox = match (min_lat, max_lat, min_lng, max_lng) {
            (Some(a), Some(b), Some(c), Some(d)) => Some(serde_json::json!({
                "min_lat": a,
                "max_lat": b,
                "min_lng": c,
                "max_lng": d,
            })),
            _ => None,
        };
        Self {
            current_location,
            bbox,
            grid_size_km: num(&q.grid_size_km),
            top_n: q.top_n.as_ref().and_then(|s| s.parse::<i64>().ok()),
            survey_time_hours: num(&q.survey_time_hours),
            surveyor_speed_kmh: num(&q.surveyor_speed_kmh),
            influence_radius_km: num(&q.influence_radius_km),
            spatial_weight: num(&q.spatial_weight),
        }
    }
}

impl SurveyParsed {
    fn into_body(self, points: Vec<serde_json::Value>) -> serde_json::Value {
        let mut body = serde_json::Map::new();
        body.insert("points".to_string(), serde_json::Value::Array(points));
        if let Some(v) = self.current_location {
            body.insert("current_location".to_string(), v);
        }
        if let Some(v) = self.bbox {
            body.insert("bbox".to_string(), v);
        }
        let mut push = |key: &str, value: Option<serde_json::Value>| {
            if let Some(v) = value {
                body.insert(key.to_string(), v);
            }
        };
        push("grid_size_km", self.grid_size_km.map(|v| serde_json::json!(v)));
        push("top_n", self.top_n.map(|v| serde_json::json!(v)));
        push("survey_time_hours", self.survey_time_hours.map(|v| serde_json::json!(v)));
        push("surveyor_speed_kmh", self.surveyor_speed_kmh.map(|v| serde_json::json!(v)));
        push("influence_radius_km", self.influence_radius_km.map(|v| serde_json::json!(v)));
        push("spatial_weight", self.spatial_weight.map(|v| serde_json::json!(v)));
        serde_json::Value::Object(body)
    }
}

/// `featureLink` for a featured pin category.
fn feature_link_for(category: &str) -> &'static str {
    match category {
        "stem" => "/map?tool=stem",
        "green" => "/map?tool=green",
        "summer" => "/map?tool=summer",
        "wifi" => "/map?tool=wifi",
        "donate" => "/map?tool=donate",
        "market" => "/map?tool=market",
        "job" => "/career/jobs",
        "hackathon" => "/hackathon",
        _ => "/map",
    }
}

/// Địa danh "Thành phố Đồng Nai" dùng để neo ghim cho các bảng chỉ có tên địa
/// danh dạng text (`jobs`, `hackathons`) — không có cột toạ độ.
///
/// Chính sách dữ liệu §26 cấm bịa toạ độ: chỉ tin thật sự nhắc một địa danh
/// trong vùng mới được ghim, tại đúng địa danh đó.
///
/// Địa danh cấp huyện/xã/phường trong tỉnh. Chỉ dạng CÓ DẤU: bản không dấu
/// khớp nhầm hàng loạt ("di an" ↔ "đi ăn", "dat do" ↔ "đạt độ").
/// Sắp từ cụ thể → chung; hàm trả match ĐẦU TIÊN.
const PROVINCE_DISTRICTS: &[(&str, f64, f64)] = &[
    ("biên hòa", 10.9574, 106.8427),
    ("biên hoà", 10.9574, 106.8427),
    ("long khánh", 10.9312, 107.2432),
    ("long thành", 10.7919, 106.9457),
    ("nhơn trạch", 10.7010, 106.8862),
    ("trảng bom", 10.9530, 107.0050),
    ("xuân lộc", 10.9300, 107.3900),
    ("vĩnh cửu", 11.0944, 107.0388),
    ("định quán", 11.1400, 107.3600),
    ("tân phú", 11.2600, 107.4300),
    ("cẩm mỹ", 10.7800, 107.2200),
    ("thống nhất", 10.9400, 107.1500),
    ("thủ dầu một", 10.9800, 106.6520),
    ("dĩ an", 10.9060, 106.7700),
    ("thuận an", 10.9500, 106.7000),
    ("bến cát", 11.1300, 106.6000),
    ("tân uyên", 11.0700, 106.7700),
    ("bàu bàng", 11.2700, 106.6200),
    ("dầu tiếng", 11.3200, 106.4000),
    ("phú giáo", 11.3000, 106.7500),
    ("vũng tàu", 10.3460, 107.0843),
    ("bà rịa", 10.4963, 107.1685),
    ("phú mỹ", 10.5700, 107.1000),
    ("long điền", 10.4600, 107.2000),
    ("đất đỏ", 10.4900, 107.2900),
    ("xuyên mộc", 10.5500, 107.4000),
    ("châu đức", 10.6200, 107.2500),
    ("côn đảo", 8.6830, 106.6080),
];

/// Tên 3 tỉnh cũ gộp thành Thành phố Đồng Nai — mức khớp cuối cùng.
const PROVINCE_REGIONS: &[(&str, f64, f64)] = &[
    ("đồng nai", 10.9574, 106.8427),
    ("bình dương", 10.9800, 106.6520),
    ("bà rịa - vũng tàu", 10.4963, 107.1685),
    ("bà rịa – vũng tàu", 10.4963, 107.1685),
];

/// Tỉnh/thành khác: nếu bài chỉ nhắc tới những nơi này thì địa danh cấp huyện
/// trùng tên (quận Tân Phú, Phú Mỹ…) không được coi là trong tỉnh.
const COMPETING_PROVINCES: &[&str] = &[
    "hồ chí minh",
    "tp. hcm",
    "tp.hcm",
    "tp hcm",
    "tphcm",
    "sài gòn",
    "hà nội",
    "đà nẵng",
    "cần thơ",
    "hải phòng",
    "nghệ an",
    "thanh hóa",
    "quảng ninh",
    "bắc ninh",
    "hưng yên",
    "thái bình",
    "quảng ngãi",
];

/// Địa danh có bị gắn tiền tố "quận"/"q." không.
///
/// "Quận" chỉ tồn tại ở TP.HCM (tỉnh dùng huyện / thành phố / thị xã / phường /
/// xã), nên "quận Tân Phú" là bằng chứng **chống lại** việc neo vào tỉnh.
fn has_urban_prefix(haystack: &str, needle: &str) -> bool {
    let Some(pos) = haystack.find(needle) else {
        return false;
    };
    let tail: String = haystack[..pos].chars().rev().take(8).collect();
    let tail: String = tail.chars().rev().collect();
    let tail = tail.trim_end();
    tail.ends_with("quận") || tail.ends_with("q.")
}

/// Rải các ghim trùng toạ độ ra quanh tâm theo vòng xoắn ốc.
///
/// Nhiều tin (job/hackathon) cùng neo vào một địa danh → cùng toạ độ → các marker
/// chồng khít, chỉ thấy 1 ghim dù có 57 tin. Mỗi bước ~0,0018° (~200 m) theo
/// vòng xoắn ốc, `seq = 0` trả đúng toạ độ gốc.
fn spiral_offset(lat: f64, lng: f64, seq: usize) -> (f64, f64) {
    if seq == 0 {
        return (lat, lng);
    }
    const STEP_DEG: f64 = 0.0018; // ~200 m
    const PER_RING: usize = 8;
    let ring = ((seq + PER_RING - 1) / PER_RING) as f64;
    let idx = ((seq - 1) % PER_RING) as f64;
    let angle = idx * (std::f64::consts::TAU / PER_RING as f64);
    let radius = ring * STEP_DEG;
    // Kinh độ co lại theo vĩ độ (cos φ) để vòng tròn không bị dẹt.
    let lng_scale = lat.to_radians().cos().max(0.2);
    (
        lat + radius * angle.sin(),
        lng + (radius * angle.cos()) / lng_scale,
    )
}

/// `haystack` chứa `needle` như một từ trọn vẹn (không dính chữ liền kề).
fn contains_word(haystack: &str, needle: &str) -> bool {
    if needle.is_empty() {
        return false;
    }
    let mut start = 0usize;
    while let Some(pos) = haystack[start..].find(needle) {
        let abs = start + pos;
        let before_ok = haystack[..abs]
            .chars()
            .next_back()
            .map_or(true, |c| !c.is_alphanumeric());
        let after = abs + needle.len();
        let after_ok = haystack[after..]
            .chars()
            .next()
            .map_or(true, |c| !c.is_alphanumeric());
        if before_ok && after_ok {
            return true;
        }
        start = abs + haystack[abs..].chars().next().map(|c| c.len_utf8()).unwrap_or(1);
    }
    false
}

/// Tìm địa danh trong vùng được nhắc trong `text` (trả match ĐẦU TIÊN).
///
/// Trả cả tên địa danh để caller dùng làm `address` — nhờ vậy nhãn địa chỉ
/// luôn khớp đúng chỗ ghim đang đứng (vd. "Biên Hòa"), thay vì hiển thị
/// "Việt Nam"/"Quốc tế".
///
/// Chỉ nhận khi bằng chứng đủ chắc: địa danh cấp huyện phải đi kèm tên tỉnh,
/// hoặc bài không nhắc tỉnh/thành nào khác — tránh neo tin TP.HCM/Hà Nội vào
/// huyện trùng tên trong tỉnh (quận Tân Phú, Phú Mỹ…). Không xác định được thì
/// bỏ tin, **không** bịa toạ độ (§26).
fn province_anchor_named(text: &str) -> Option<(&'static str, f64, f64)> {
    let low = text.to_lowercase();
    // "Phú Mỹ Hưng" là khu đô thị TP.HCM — che đi để không khớp "Phú Mỹ".
    let low = low.replace("phú mỹ hưng", " ");

    let province_stated = PROVINCE_REGIONS
        .iter()
        .any(|(needle, _, _)| contains_word(&low, needle));
    let competing = !province_stated
        && COMPETING_PROVINCES.iter().any(|p| contains_word(&low, p));

    if !competing {
        // Tên tỉnh viết đầy đủ ("Bà Rịa - Vũng Tàu") phải thắng các huyện
        // thành phần ("Vũng Tàu", "Bà Rịa") — nếu không ghim sẽ lệch sang
        // thành phố Vũng Tàu thay vì tâm tỉnh.
        if let Some(found) = PROVINCE_REGIONS
            .iter()
            .find(|(name, _, _)| name.contains('-') && contains_word(&low, name))
        {
            return Some((found.0, found.1, found.2));
        }
        for (name, lat, lng) in PROVINCE_DISTRICTS {
            if !contains_word(&low, name) {
                continue;
            }
            // "quận Tân Phú" là TP.HCM — "quận" không có trong tỉnh.
            if has_urban_prefix(&low, name) {
                continue;
            }
            // "thống nhất" / "thủ dầu một" trùng cụm thường ("phương án thống
            // nhất"…) → chỉ nhận khi viết hoa đúng tên riêng.
            if *name == "thống nhất"
                && !text.contains("Thống Nhất")
                && !text.contains("THỐNG NHẤT")
            {
                continue;
            }
            return Some((name, *lat, *lng));
        }
    }

    PROVINCE_REGIONS
        .iter()
        .find(|(needle, _, _)| contains_word(&low, needle))
        .map(|(name, lat, lng)| (*name, *lat, *lng))
}

/// Tên địa danh dạng Title Case để hiển thị: "biên hòa" → "Biên Hòa",
/// "bà rịa – vũng tàu" → "Bà Rịa – Vũng Tàu".
fn anchor_display_name(name: &str) -> String {
    let mut out = String::with_capacity(name.len());
    let mut word_start = true;
    for ch in name.chars() {
        if ch.is_whitespace() {
            out.push(ch);
            word_start = true;
        } else if word_start {
            out.extend(ch.to_uppercase());
            word_start = false;
        } else {
            out.push(ch);
        }
    }
    out
}

/// A valid latitude (±90°) / longitude (±180°) pair.
fn is_valid_latlng(lat: f64, lng: f64) -> bool {
    lat >= -90.0 && lat <= 90.0 && lng >= -180.0 && lng <= 180.0
}

/// `POINT (lng lat)` EWKT text (the `ST_AsText` of a geography point) →
/// `(lng, lat)`.
fn parse_ewkt_point(value: Option<&str>) -> Option<(f64, f64)> {
    let s = value?;
    let inner = s.trim()
        .trim_start_matches("POINT")
        .trim_start_matches('(')
        .trim_end_matches(')');
    let mut parts = inner.split_whitespace();
    let lng = parts.next()?.parse::<f64>().ok()?;
    let lat = parts.next()?.parse::<f64>().ok()?;
    Some((lng, lat))
}
