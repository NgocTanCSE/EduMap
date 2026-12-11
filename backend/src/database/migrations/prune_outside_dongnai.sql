-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- ============================================================================
-- EduMap — LỌC DỮ LIỆU VỀ ĐÚNG VÙNG "THÀNH PHỐ ĐỒNG NAI" (2025)
-- ============================================================================
-- Vùng mới = Đồng Nai + Bình Dương + Bà Rịa–Vũng Tàu.
-- Ranh giới: geoBoundaries VNM-ADM1 simplified (CC BY 4.0).
--
-- Xoá mọi bản ghi nằm NGOÀI đa giác; chỉ xoá dòng crawler/seed
-- (created_by IS NULL) nên ghim người dùng tự tạo được giữ lại.
-- Idempotent: chạy lại không còn gì để xoá.
-- Sinh bởi scripts/build_prune_sql.py
-- ============================================================================

DO $$
DECLARE
    n int;
    dn geometry := ST_GeomFromText($wkt$MULTIPOLYGON(((107.4923 10.7196, 107.4917 10.7223, 107.4973 10.7394, 107.5074 10.7493, 107.5018 10.7642, 107.5069 10.7753, 107.5119 10.7792, 107.5243 10.7814, 107.5361 10.788, 107.544 10.7974, 107.5513 10.8129, 107.5524 10.8267, 107.5412 10.8565, 107.5395 10.8808, 107.544 10.9106, 107.5412 10.9255, 107.5412 10.9443, 107.531 10.9677, 107.5301 10.9841, 107.5231 10.9987, 107.5038 11.0117, 107.4853 11.016, 107.4616 11.0186, 107.4379 11.0255, 107.4238 11.0307, 107.3983 11.0462, 107.4335 11.0893, 107.4458 11.0971, 107.4493 11.1143, 107.4449 11.1264, 107.4405 11.1514, 107.4642 11.1799, 107.4809 11.2178, 107.4923 11.2333, 107.5143 11.2462, 107.531 11.2747, 107.5284 11.3238, 107.5319 11.3488, 107.5345 11.3571, 107.512 11.3735, 107.5022 11.3834, 107.4902 11.3989, 107.4876 11.4157, 107.4848 11.424, 107.48 11.4293, 107.474 11.4312, 107.4664 11.4299, 107.4554 11.4247, 107.4462 11.4244, 107.4392 11.4281, 107.4348 11.433, 107.438 11.4442, 107.4421 11.4501, 107.449 11.4544, 107.4645 11.4743, 107.4652 11.4792, 107.4573 11.4876, 107.4519 11.4966, 107.4447 11.5019, 107.4354 11.5063, 107.414 11.5142, 107.3976 11.518, 107.3846 11.5172, 107.3763 11.5224, 107.3731 11.5291, 107.3607 11.5416, 107.3465 11.5476, 107.3136 11.5464, 107.306 11.5426, 107.2568 11.5322, 107.2243 11.5236, 107.1707 11.5064, 107.1408 11.4987, 107.1048 11.484, 107.0837 11.4702, 107.0705 11.4427, 107.0714 11.4091, 107.0521 11.3798, 107.0336 11.3574, 106.9703 11.3109, 106.9495 11.3054, 106.944 11.304, 106.9325 11.2773, 106.9211 11.2566, 106.9062 11.2204, 106.9 11.2143, 106.9 11.1928, 106.915 11.179, 106.9369 11.1643, 106.9492 11.1359, 106.9492 11.1074, 106.9369 11.0565, 106.9097 11.0194, 106.8763 11.0134, 106.8499 11.0169, 106.8113 11.0194, 106.7831 11.0056, 106.7673 10.9824, 106.77 10.9522, 106.7743 10.9245, 106.8033 10.9107, 106.8113 10.9098, 106.8244 10.9082, 106.8411 10.8831, 106.8429 10.8512, 106.8701 10.821, 106.8772 10.8029, 106.8701 10.7787, 106.8631 10.7692, 106.8473 10.7536, 106.828 10.7433, 106.7946 10.7303, 106.7726 10.7157, 106.7471 10.7018, 106.7286 10.6889, 106.7374 10.663, 106.7533 10.6422, 106.7849 10.6267, 106.8165 10.6146, 106.8359 10.6112, 106.8534 10.6112, 106.8798 10.6077, 106.8904 10.5982, 106.9009 10.5818, 106.9114 10.574, 106.9343 10.5585, 106.9703 10.5446, 106.9835 10.5498, 106.9888 10.5619, 106.9844 10.5783, 106.9844 10.5878, 106.9879 10.5991, 107.0072 10.606, 107.0037 10.6215, 107.0107 10.6371, 107.0231 10.6509, 107.0354 10.6578, 107.0784 10.6414, 107.0986 10.6517, 107.1197 10.6673, 107.1276 10.6932, 107.1285 10.7079, 107.1311 10.7174, 107.1593 10.7295, 107.1733 10.7416, 107.1883 10.7441, 107.2067 10.7303, 107.2322 10.7234, 107.2638 10.7182, 107.2788 10.7062, 107.2814 10.6837, 107.2946 10.6552, 107.328 10.6569, 107.3429 10.6751, 107.3596 10.7044, 107.386 10.7407, 107.4053 10.7571, 107.4203 10.7545, 107.4475 10.7424, 107.4765 10.7226, 107.4923 10.7196)), ((106.4644 11.1296, 106.4682 11.1272, 106.4764 11.1342, 106.4914 11.1342, 106.5037 11.1298, 106.5186 11.0953, 106.5221 11.0626, 106.5274 11.0574, 106.5502 11.0479, 106.5713 11.0436, 106.6003 11.0315, 106.6118 11.0108, 106.6179 10.9918, 106.6337 10.9565, 106.6715 10.9082, 106.6917 10.8754, 106.7111 10.8633, 106.7322 10.8633, 106.7541 10.8685, 106.7691 10.8745, 106.8069 10.8849, 106.8121 10.9021, 106.8113 10.9098, 106.8033 10.9107, 106.7743 10.9245, 106.77 10.9522, 106.7673 10.9824, 106.7831 11.0056, 106.8113 11.0194, 106.8499 11.0169, 106.8763 11.0134, 106.9097 11.0194, 106.9369 11.0565, 106.9492 11.1074, 106.9492 11.1359, 106.9369 11.1643, 106.915 11.179, 106.9 11.1928, 106.9 11.2143, 106.9062 11.2204, 106.9211 11.2566, 106.9325 11.2773, 106.944 11.304, 106.9495 11.3054, 106.9248 11.3107, 106.9198 11.3174, 106.9079 11.3202, 106.896 11.3171, 106.8859 11.3118, 106.8557 11.291, 106.8453 11.2973, 106.8481 11.3217, 106.8478 11.3294, 106.8445 11.3372, 106.8353 11.3389, 106.8049 11.3389, 106.783 11.3411, 106.7695 11.351, 106.7633 11.3698, 106.7684 11.3918, 106.7768 11.399, 106.7948 11.4205, 106.7926 11.4326, 106.7723 11.4453, 106.7594 11.4337, 106.7453 11.4106, 106.6947 11.3615, 106.6829 11.3444, 106.6699 11.3323, 106.6519 11.3201, 106.6345 11.324, 106.6086 11.3427, 106.5721 11.3372, 106.5563 11.3494, 106.5518 11.3615, 106.549 11.378, 106.5546 11.3891, 106.5681 11.4012, 106.5704 11.4216, 106.5659 11.4277, 106.5147 11.4519, 106.495 11.4635, 106.4714 11.4729, 106.4506 11.4751, 106.4464 11.4727, 106.4438 11.4712, 106.436 11.4569, 106.3988 11.4111, 106.3853 11.3758, 106.3707 11.3461, 106.3654 11.3245, 106.3629 11.3065, 106.3629 11.2793, 106.3816 11.2203, 106.4025 11.1903, 106.4169 11.1642, 106.4277 11.1515, 106.4507 11.1395, 106.4644 11.1296)), ((107.0072 10.606, 107.0113 10.6034, 107.022 10.5918, 107.0243 10.5802, 107.0158 10.5581, 107.0226 10.547, 107.031 10.5415, 107.0147 10.5072, 107.0143 10.4937, 107.0282 10.4668, 107.0395 10.4585, 107.0586 10.4408, 107.0738 10.4381, 107.0997 10.4359, 107.1086 10.4259, 107.1081 10.4088, 107.0946 10.3988, 107.067 10.3899, 107.0625 10.37, 107.0635 10.3606, 107.0758 10.3346, 107.0828 10.3268, 107.0907 10.332, 107.0995 10.3441, 107.1109 10.3536, 107.1382 10.3692, 107.154 10.383, 107.1725 10.4046, 107.1812 10.4098, 107.1883 10.4081, 107.2076 10.3977, 107.2164 10.3882, 107.2322 10.3761, 107.2524 10.377, 107.2718 10.3899, 107.2858 10.4029, 107.3025 10.4245, 107.3236 10.4401, 107.3368 10.4548, 107.3552 10.4608, 107.3816 10.4651, 107.4317 10.4651, 107.4493 10.4712, 107.4642 10.4876, 107.4827 10.4962, 107.5126 10.5058, 107.5249 10.5222, 107.5424 10.5377, 107.5459 10.544, 107.5436 10.5544, 107.5333 10.5686, 107.5153 10.6217, 107.508 10.6515, 107.5074 10.6642, 107.5035 10.6819, 107.4923 10.7196, 107.4765 10.7226, 107.4475 10.7424, 107.4203 10.7545, 107.4053 10.7571, 107.386 10.7407, 107.3596 10.7044, 107.3429 10.6751, 107.328 10.6569, 107.2946 10.6552, 107.2814 10.6837, 107.2788 10.7062, 107.2638 10.7182, 107.2322 10.7234, 107.2067 10.7303, 107.1883 10.7441, 107.1733 10.7416, 107.1593 10.7295, 107.1311 10.7174, 107.1285 10.7079, 107.1276 10.6932, 107.1197 10.6673, 107.0986 10.6517, 107.0784 10.6414, 107.0354 10.6578, 107.0231 10.6509, 107.0107 10.6371, 107.0037 10.6215, 107.0072 10.606)))$wkt$, 4326);
BEGIN
    BEGIN
        DELETE FROM locations
         WHERE (coordinates IS NOT NULL AND NOT ST_Intersects(coordinates::geometry, dn))
           AND (to_jsonb(locations.*)->>'created_by') IS NULL;
        GET DIAGNOSTICS n = ROW_COUNT;
        IF n > 0 THEN
            RAISE NOTICE 'locations: removed % rows outside Dong Nai', n;
        END IF;
    EXCEPTION WHEN others THEN
        RAISE WARNING 'locations: skip (% )', SQLERRM;
    END;

    BEGIN
        DELETE FROM map_points
         WHERE (location IS NOT NULL AND NOT ST_Intersects(location::geometry, dn))
           AND (to_jsonb(map_points.*)->>'created_by') IS NULL;
        GET DIAGNOSTICS n = ROW_COUNT;
        IF n > 0 THEN
            RAISE NOTICE 'map_points: removed % rows outside Dong Nai', n;
        END IF;
    EXCEPTION WHEN others THEN
        RAISE WARNING 'map_points: skip (% )', SQLERRM;
    END;

    BEGIN
        DELETE FROM shared_items
         WHERE (lng IS NOT NULL AND lat IS NOT NULL AND NOT ST_Intersects(ST_SetSRID(ST_MakePoint(lng, lat), 4326), dn))
           AND (to_jsonb(shared_items.*)->>'created_by') IS NULL;
        GET DIAGNOSTICS n = ROW_COUNT;
        IF n > 0 THEN
            RAISE NOTICE 'shared_items: removed % rows outside Dong Nai', n;
        END IF;
    EXCEPTION WHEN others THEN
        RAISE WARNING 'shared_items: skip (% )', SQLERRM;
    END;

    BEGIN
        DELETE FROM resources
         WHERE (lng IS NOT NULL AND lat IS NOT NULL AND NOT ST_Intersects(ST_SetSRID(ST_MakePoint(lng, lat), 4326), dn))
           AND (to_jsonb(resources.*)->>'created_by') IS NULL;
        GET DIAGNOSTICS n = ROW_COUNT;
        IF n > 0 THEN
            RAISE NOTICE 'resources: removed % rows outside Dong Nai', n;
        END IF;
    EXCEPTION WHEN others THEN
        RAISE WARNING 'resources: skip (% )', SQLERRM;
    END;

    BEGIN
        DELETE FROM resource_requests
         WHERE (lng IS NOT NULL AND lat IS NOT NULL AND NOT ST_Intersects(ST_SetSRID(ST_MakePoint(lng, lat), 4326), dn))
           AND (to_jsonb(resource_requests.*)->>'created_by') IS NULL;
        GET DIAGNOSTICS n = ROW_COUNT;
        IF n > 0 THEN
            RAISE NOTICE 'resource_requests: removed % rows outside Dong Nai', n;
        END IF;
    EXCEPTION WHEN others THEN
        RAISE WARNING 'resource_requests: skip (% )', SQLERRM;
    END;

    BEGIN
        DELETE FROM internships
         WHERE (location_point IS NOT NULL AND NOT ST_Intersects(location_point::geometry, dn))
           AND (to_jsonb(internships.*)->>'created_by') IS NULL;
        GET DIAGNOSTICS n = ROW_COUNT;
        IF n > 0 THEN
            RAISE NOTICE 'internships: removed % rows outside Dong Nai', n;
        END IF;
    EXCEPTION WHEN others THEN
        RAISE WARNING 'internships: skip (% )', SQLERRM;
    END;

    BEGIN
        DELETE FROM learning_spots
         WHERE (location IS NOT NULL AND NOT ST_Intersects(location::geometry, dn))
           AND (to_jsonb(learning_spots.*)->>'created_by') IS NULL;
        GET DIAGNOSTICS n = ROW_COUNT;
        IF n > 0 THEN
            RAISE NOTICE 'learning_spots: removed % rows outside Dong Nai', n;
        END IF;
    EXCEPTION WHEN others THEN
        RAISE WARNING 'learning_spots: skip (% )', SQLERRM;
    END;

    BEGIN
        DELETE FROM educational_points
         WHERE (location IS NOT NULL AND NOT ST_Intersects(location::geometry, dn))
           AND (to_jsonb(educational_points.*)->>'created_by') IS NULL;
        GET DIAGNOSTICS n = ROW_COUNT;
        IF n > 0 THEN
            RAISE NOTICE 'educational_points: removed % rows outside Dong Nai', n;
        END IF;
    EXCEPTION WHEN others THEN
        RAISE WARNING 'educational_points: skip (% )', SQLERRM;
    END;

    BEGIN
        DELETE FROM donation_campaigns
         WHERE (location_point IS NOT NULL AND NOT ST_Intersects(location_point::geometry, dn))
           AND (to_jsonb(donation_campaigns.*)->>'created_by') IS NULL;
        GET DIAGNOSTICS n = ROW_COUNT;
        IF n > 0 THEN
            RAISE NOTICE 'donation_campaigns: removed % rows outside Dong Nai', n;
        END IF;
    EXCEPTION WHEN others THEN
        RAISE WARNING 'donation_campaigns: skip (% )', SQLERRM;
    END;

    BEGIN
        DELETE FROM events
         WHERE (location_point IS NOT NULL AND NOT ST_Intersects(location_point::geometry, dn))
           AND (to_jsonb(events.*)->>'created_by') IS NULL;
        GET DIAGNOSTICS n = ROW_COUNT;
        IF n > 0 THEN
            RAISE NOTICE 'events: removed % rows outside Dong Nai', n;
        END IF;
    EXCEPTION WHEN others THEN
        RAISE WARNING 'events: skip (% )', SQLERRM;
    END;

    BEGIN
        DELETE FROM green_challenges
         WHERE (lng IS NOT NULL AND lat IS NOT NULL AND NOT ST_Intersects(ST_SetSRID(ST_MakePoint(lng, lat), 4326), dn))
           AND (to_jsonb(green_challenges.*)->>'created_by') IS NULL;
        GET DIAGNOSTICS n = ROW_COUNT;
        IF n > 0 THEN
            RAISE NOTICE 'green_challenges: removed % rows outside Dong Nai', n;
        END IF;
    EXCEPTION WHEN others THEN
        RAISE WARNING 'green_challenges: skip (% )', SQLERRM;
    END;

    BEGIN
        DELETE FROM summer_campaigns
         WHERE (lng IS NOT NULL AND lat IS NOT NULL AND NOT ST_Intersects(ST_SetSRID(ST_MakePoint(lng, lat), 4326), dn))
           AND (to_jsonb(summer_campaigns.*)->>'created_by') IS NULL;
        GET DIAGNOSTICS n = ROW_COUNT;
        IF n > 0 THEN
            RAISE NOTICE 'summer_campaigns: removed % rows outside Dong Nai', n;
        END IF;
    EXCEPTION WHEN others THEN
        RAISE WARNING 'summer_campaigns: skip (% )', SQLERRM;
    END;

END $$;

-- Kiểm chứng: số dòng còn lại mỗi bảng
-- SELECT 'locations' t, count(*) FROM locations
-- UNION ALL SELECT 'map_points', count(*) FROM map_points
-- UNION ALL SELECT 'shared_items', count(*) FROM shared_items
-- UNION ALL SELECT 'resources', count(*) FROM resources;
