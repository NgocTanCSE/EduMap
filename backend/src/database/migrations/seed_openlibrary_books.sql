-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- Sách thật từ OpenLibrary (openlibrary.org) — không cần API key.
-- Sinh tự động 2026-12-10 bởi scripts/export_openlibrary_sql.py
-- Idempotent: chỉ chèn khi title chưa tồn tại.

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='learning_materials'
                 AND column_name='tags' AND data_type='jsonb') THEN
        ALTER TABLE learning_materials ADD COLUMN IF NOT EXISTS tags_tmp TEXT[];
        UPDATE learning_materials SET tags_tmp = CASE
            WHEN tags IS NULL THEN ARRAY[]::text[]
            WHEN jsonb_typeof(tags) = 'array'
                THEN (SELECT COALESCE(array_agg(e), ARRAY[]::text[]) FROM jsonb_array_elements_text(tags) e)
            ELSE ARRAY[tags #>> '{}']
        END;
        ALTER TABLE learning_materials DROP COLUMN tags;
        ALTER TABLE learning_materials RENAME COLUMN tags_tmp TO tags;
        ALTER TABLE learning_materials ALTER COLUMN tags SET DEFAULT '{}'::text[];
        ALTER TABLE learning_materials ALTER COLUMN tags SET NOT NULL;
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'normalize learning_materials.tags: %', SQLERRM;
END $$;


INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'NYC Quote', 'NYC Quote — Booksource (2023). Chủ đề: Giáo dục.

Nguồn chính thức: https://openlibrary.org/works/OL36724830W · Kiểm chứng: 2026-12-10', 'ebook', 'Giáo dục', 'Cơ bản', 'https://openlibrary.org/works/OL36724830W', 'https://covers.openlibrary.org/b/olid/OL36724830W-M.jpg', ARRAY['education', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'NYC Quote');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Essais', 'Essais — Montaigne, Michel de (1600). Chủ đề: Giáo dục.

Nguồn chính thức: https://openlibrary.org/works/OL1086528W · Kiểm chứng: 2026-12-10', 'ebook', 'Giáo dục', 'Cơ bản', 'https://openlibrary.org/works/OL1086528W', 'https://covers.openlibrary.org/b/olid/OL1086528W-M.jpg', ARRAY['education', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Essais');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The Elements of Style', 'The Elements of Style — William Strunk, Jr., E. B. White (1920). Chủ đề: Giáo dục.

Nguồn chính thức: https://openlibrary.org/works/OL38285W · Kiểm chứng: 2026-12-10', 'ebook', 'Giáo dục', 'Cơ bản', 'https://openlibrary.org/works/OL38285W', 'https://covers.openlibrary.org/b/olid/OL38285W-M.jpg', ARRAY['education', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The Elements of Style');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Heinemann Mathematics', 'Heinemann Mathematics — Scottish Primary Mathematics Group (1983). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL8112804W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL8112804W', 'https://covers.openlibrary.org/b/olid/OL8112804W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Heinemann Mathematics');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Elements', 'Elements — Euclid (1482). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL912133W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL912133W', 'https://covers.openlibrary.org/b/olid/OL912133W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Elements');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Philosophiae naturalis principia mathematica', 'Philosophiae naturalis principia mathematica — Sir Isaac Newton (1687). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL104736W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL104736W', 'https://covers.openlibrary.org/b/olid/OL104736W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Philosophiae naturalis principia mathematica');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Essential Maths', 'Essential Maths — Sean McArdle (1996). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL8838576W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL8838576W', 'https://covers.openlibrary.org/b/olid/OL8838576W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Essential Maths');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Differentiating Instruction With Menus', 'Differentiating Instruction With Menus — Laurie E. Westphal (2007). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL9935589W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL9935589W', 'https://covers.openlibrary.org/b/olid/OL9935589W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Differentiating Instruction With Menus');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'A Course of Pure Mathematics', 'A Course of Pure Mathematics — G. H. Hardy, T. W. Körner (1908). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL9331625W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL9331625W', 'https://covers.openlibrary.org/b/olid/OL9331625W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'A Course of Pure Mathematics');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Représentation du monde chez l''enfant', 'Représentation du monde chez l''enfant — Jean Piaget, Joan Tomlinson, Andrew Tomlinson, JEAN PIAGET, J. Piaget, Jacques Voneche, Jean Piaget (1929). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL1303751W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL1303751W', 'https://covers.openlibrary.org/b/olid/OL1303751W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Représentation du monde chez l''enfant');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Mathematics', 'Mathematics — McGraw-Hill (1998). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL14996338W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL14996338W', 'https://covers.openlibrary.org/b/olid/OL14996338W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Mathematics');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The economy of machinery and manufactures', 'The economy of machinery and manufactures — Charles Babbage (1832). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL3013355W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL3013355W', 'https://covers.openlibrary.org/b/olid/OL3013355W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The economy of machinery and manufactures');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Primary Mathematics (SPMG)', 'Primary Mathematics (SPMG) — Scottish Primary Mathematics Group (1984). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL8112803W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL8112803W', 'https://covers.openlibrary.org/b/olid/OL8112803W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Primary Mathematics (SPMG)');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Fu qiang zhai cong shu zheng quan ji', 'Fu qiang zhai cong shu zheng quan ji — Junde Yuan (1871). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL32337132W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL32337132W', 'https://covers.openlibrary.org/b/olid/OL32337132W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Fu qiang zhai cong shu zheng quan ji');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'La science et l''hypothèse', 'La science et l''hypothèse — Henri Poincaré (1900). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL708894W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL708894W', 'https://covers.openlibrary.org/b/olid/OL708894W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'La science et l''hypothèse');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Linear algebra and its applications', 'Linear algebra and its applications — David C. Lay, Lay, Davic C. Lay, Steven R. Lay, Judi J. McDonald, Addison-Wesley Publishing Staff, Pearson Education Staff, David Lay, Judi McDonald, David C. Lay; Steven R. Lay; Judi J. McDonald, Jud (1994). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL47604W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL47604W', 'https://covers.openlibrary.org/b/olid/OL47604W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Linear algebra and its applications');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Eureka Math - a Story of Units', 'Eureka Math - a Story of Units — Great Minds (2014). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL34424617W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL34424617W', 'https://covers.openlibrary.org/b/olid/OL34424617W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Eureka Math - a Story of Units');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Introductory Mathematical Analysis', 'Introductory Mathematical Analysis — Ernest F. Haeussler, Richard S. Paul (1973). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL1826387W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL1826387W', 'https://covers.openlibrary.org/b/olid/OL1826387W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Introductory Mathematical Analysis');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Addison-Wesley Mathematics', 'Addison-Wesley Mathematics — Robert E. Eicholz, Phares G. O''Daffer, Randall I. Charles, Sharon L. Young, Carne S. Barnett, Stanley R. Clemens, Gloria F. Gilmer, Andy Reeves, Freddie L. Renfro, Mary M. Thompson, Carol A. Thornton (1985). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL15132203W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL15132203W', 'https://covers.openlibrary.org/b/olid/OL15132203W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Addison-Wesley Mathematics');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'A course of modern analysis', 'A course of modern analysis — E. T. Whittaker, G. N. Watson (1902). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL1317803W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL1317803W', 'https://covers.openlibrary.org/b/olid/OL1317803W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'A course of modern analysis');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Mathematical Essays and Recreations', 'Mathematical Essays and Recreations — Hermann Schubert, Thomas J. McCormack (1899). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL28509869W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL28509869W', 'https://covers.openlibrary.org/b/olid/OL28509869W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Mathematical Essays and Recreations');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Mathematics in Action - G.C.S.E.and Scottish Standard Grade (Mathematics in Action)', 'Mathematics in Action - G.C.S.E.and Scottish Standard Grade (Mathematics in Action) — Mathematics in Action Group (1986). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL7996289W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL7996289W', 'https://covers.openlibrary.org/b/olid/OL7996289W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Mathematics in Action - G.C.S.E.and Scottish Standard Grade (Mathematics in Action)');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'A natural approach to mathematics', 'A natural approach to mathematics — Harold William Clayton (1965). Chủ đề: Toán học.

Nguồn chính thức: https://openlibrary.org/works/OL10553259W · Kiểm chứng: 2026-12-10', 'ebook', 'Toán học', 'Trung cấp', 'https://openlibrary.org/works/OL10553259W', 'https://covers.openlibrary.org/b/olid/OL10553259W-M.jpg', ARRAY['mathematics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'A natural approach to mathematics');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The ABC of atoms', 'The ABC of atoms — Bertrand Russell (1923). Chủ đề: Vật lý.

Nguồn chính thức: https://openlibrary.org/works/OL1088556W · Kiểm chứng: 2026-12-10', 'ebook', 'Vật lý', 'Trung cấp', 'https://openlibrary.org/works/OL1088556W', 'https://covers.openlibrary.org/b/olid/OL1088556W-M.jpg', ARRAY['physics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The ABC of atoms');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Über die spezielle und die allgemeine Relativitätstheorie', 'Über die spezielle und die allgemeine Relativitätstheorie — Albert Einstein (1917). Chủ đề: Vật lý.

Nguồn chính thức: https://openlibrary.org/works/OL1214190W · Kiểm chứng: 2026-12-10', 'ebook', 'Vật lý', 'Trung cấp', 'https://openlibrary.org/works/OL1214190W', 'https://covers.openlibrary.org/b/olid/OL1214190W-M.jpg', ARRAY['physics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Über die spezielle und die allgemeine Relativitätstheorie');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Physics', 'Physics — Aristotle (1472). Chủ đề: Vật lý.

Nguồn chính thức: https://openlibrary.org/works/OL151632W · Kiểm chứng: 2026-12-10', 'ebook', 'Vật lý', 'Trung cấp', 'https://openlibrary.org/works/OL151632W', 'https://covers.openlibrary.org/b/olid/OL151632W-M.jpg', ARRAY['physics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Physics');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Facundo, or, civilization and barbarism', 'Facundo, or, civilization and barbarism — Domingo Faustino Sarmiento, Domingo Faustino Sarmiento, Domingo F. Sarmiento, 12 (1868). Chủ đề: Vật lý.

Nguồn chính thức: https://openlibrary.org/works/OL1161881W · Kiểm chứng: 2026-12-10', 'ebook', 'Vật lý', 'Trung cấp', 'https://openlibrary.org/works/OL1161881W', 'https://covers.openlibrary.org/b/olid/OL1161881W-M.jpg', ARRAY['physics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Facundo, or, civilization and barbarism');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'How Things Work', 'How Things Work — Louis A. Bloomfield (1995). Chủ đề: Vật lý.

Nguồn chính thức: https://openlibrary.org/works/OL8206804W · Kiểm chứng: 2026-12-10', 'ebook', 'Vật lý', 'Trung cấp', 'https://openlibrary.org/works/OL8206804W', 'https://covers.openlibrary.org/b/olid/OL8206804W-M.jpg', ARRAY['physics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'How Things Work');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Progress in optics', 'Progress in optics — Emil Wolf, E. Brambilla (1963). Chủ đề: Vật lý.

Nguồn chính thức: https://openlibrary.org/works/OL16996964W · Kiểm chứng: 2026-12-10', 'ebook', 'Vật lý', 'Trung cấp', 'https://openlibrary.org/works/OL16996964W', 'https://covers.openlibrary.org/b/olid/OL16996964W-M.jpg', ARRAY['physics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Progress in optics');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Mein Weltbild', 'Mein Weltbild — Albert Einstein, Neil Berger (1934). Chủ đề: Vật lý.

Nguồn chính thức: https://openlibrary.org/works/OL1214254W · Kiểm chứng: 2026-12-10', 'ebook', 'Vật lý', 'Trung cấp', 'https://openlibrary.org/works/OL1214254W', 'https://covers.openlibrary.org/b/olid/OL1214254W-M.jpg', ARRAY['physics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Mein Weltbild');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The Nature of the Physical World', 'The Nature of the Physical World — Arthur Stanley Eddington (1928). Chủ đề: Vật lý.

Nguồn chính thức: https://openlibrary.org/works/OL1107462W · Kiểm chứng: 2026-12-10', 'ebook', 'Vật lý', 'Trung cấp', 'https://openlibrary.org/works/OL1107462W', 'https://covers.openlibrary.org/b/olid/OL1107462W-M.jpg', ARRAY['physics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The Nature of the Physical World');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Physics for scientists and engineers', 'Physics for scientists and engineers — Paul A. Tipler, Gene Mosca (1990). Chủ đề: Vật lý.

Nguồn chính thức: https://openlibrary.org/works/OL1984422W · Kiểm chứng: 2026-12-10', 'ebook', 'Vật lý', 'Trung cấp', 'https://openlibrary.org/works/OL1984422W', 'https://covers.openlibrary.org/b/olid/OL1984422W-M.jpg', ARRAY['physics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Physics for scientists and engineers');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Novum organum', 'Novum organum — Francis Bacon (1620). Chủ đề: Vật lý.

Nguồn chính thức: https://openlibrary.org/works/OL69399W · Kiểm chứng: 2026-12-10', 'ebook', 'Vật lý', 'Trung cấp', 'https://openlibrary.org/works/OL69399W', 'https://covers.openlibrary.org/b/olid/OL69399W-M.jpg', ARRAY['physics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Novum organum');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Advances in Chemical Physics', 'Advances in Chemical Physics — Stuart A. Rice (2003). Chủ đề: Vật lý.

Nguồn chính thức: https://openlibrary.org/works/OL20454641W · Kiểm chứng: 2026-12-10', 'ebook', 'Vật lý', 'Trung cấp', 'https://openlibrary.org/works/OL20454641W', 'https://covers.openlibrary.org/b/olid/OL20454641W-M.jpg', ARRAY['physics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Advances in Chemical Physics');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Fundamentals Of Electricity And Magnetism', 'Fundamentals Of Electricity And Magnetism — McGraw-Hill (2001). Chủ đề: Vật lý.

Nguồn chính thức: https://openlibrary.org/works/OL14996328W · Kiểm chứng: 2026-12-10', 'ebook', 'Vật lý', 'Trung cấp', 'https://openlibrary.org/works/OL14996328W', 'https://covers.openlibrary.org/b/olid/OL14996328W-M.jpg', ARRAY['physics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Fundamentals Of Electricity And Magnetism');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Fundamentals of physics', 'Fundamentals of physics — David Halliday, Robert Resnick, Jearl  Walker (1970). Chủ đề: Vật lý.

Nguồn chính thức: https://openlibrary.org/works/OL2538490W · Kiểm chứng: 2026-12-10', 'ebook', 'Vật lý', 'Trung cấp', 'https://openlibrary.org/works/OL2538490W', 'https://covers.openlibrary.org/b/olid/OL2538490W-M.jpg', ARRAY['physics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Fundamentals of physics');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Fu qiang zhai cong shu xu quan ji', 'Fu qiang zhai cong shu xu quan ji — Junde Yuan (1897). Chủ đề: Vật lý.

Nguồn chính thức: https://openlibrary.org/works/OL32337130W · Kiểm chứng: 2026-12-10', 'ebook', 'Vật lý', 'Trung cấp', 'https://openlibrary.org/works/OL32337130W', 'https://covers.openlibrary.org/b/olid/OL32337130W-M.jpg', ARRAY['physics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Fu qiang zhai cong shu xu quan ji');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Madame Curie', 'Madame Curie — Eve Curie (1937). Chủ đề: Vật lý.

Nguồn chính thức: https://openlibrary.org/works/OL1439437W · Kiểm chứng: 2026-12-10', 'ebook', 'Vật lý', 'Trung cấp', 'https://openlibrary.org/works/OL1439437W', 'https://covers.openlibrary.org/b/olid/OL1439437W-M.jpg', ARRAY['physics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Madame Curie');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'A system of natural philosophy: in which are explained the principles of mechanics, hydrostatics, hydraulics, pneumatics, acoustics, optics ..', 'A system of natural philosophy: in which are explained the principles of mechanics, hydrostatics, hydraulics, pneumatics, acoustics, optics .. — J. L. Comstock (1830). Chủ đề: Vật lý.

Nguồn chính thức: https://openlibrary.org/works/OL5226962W · Kiểm chứng: 2026-12-10', 'ebook', 'Vật lý', 'Trung cấp', 'https://openlibrary.org/works/OL5226962W', 'https://covers.openlibrary.org/b/olid/OL5226962W-M.jpg', ARRAY['physics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'A system of natural philosophy: in which are explained the principles of mechanics, hydrostatics, hydraulics, pneumatics, acoustics, optics ..');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The Golden Bough', 'The Golden Bough — James George Frazer (1890). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL1159648W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL1159648W', 'https://covers.openlibrary.org/b/olid/OL1159648W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The Golden Bough');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT '[William Wheeler Hubbell, authorized to apply for patents.]', '[William Wheeler Hubbell, authorized to apply for patents.] — United States. Congress. Senate. Committee on Patents (1858). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL7574091W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL7574091W', 'https://covers.openlibrary.org/b/olid/OL7574091W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = '[William Wheeler Hubbell, authorized to apply for patents.]');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Advances in Heterocyclic Chemistry', 'Advances in Heterocyclic Chemistry — Alan R. Katritzky, Jeanne Mund Lagowski, A. J. Boulton (1963). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL120822W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL120822W', 'https://covers.openlibrary.org/b/olid/OL120822W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Advances in Heterocyclic Chemistry');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Annual reports on NMR spectroscopy', 'Annual reports on NMR spectroscopy — Graham A. Webb (1979). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL16927878W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL16927878W', 'https://covers.openlibrary.org/b/olid/OL16927878W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Annual reports on NMR spectroscopy');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Chemistry, A Molecular Approach', 'Chemistry, A Molecular Approach — Nivaldo J. Tro (1996). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL2739810W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL2739810W', 'https://covers.openlibrary.org/b/olid/OL2739810W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Chemistry, A Molecular Approach');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The sceptical chymist; or, Chymico-physical doubts & paradoxes', 'The sceptical chymist; or, Chymico-physical doubts & paradoxes — Robert Boyle (1661). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL28184W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL28184W', 'https://covers.openlibrary.org/b/olid/OL28184W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The sceptical chymist; or, Chymico-physical doubts & paradoxes');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Studies in Natural Products Chemistry', 'Studies in Natural Products Chemistry — Atta-ur- Rahman (1995). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL20736108W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL20736108W', 'https://covers.openlibrary.org/b/olid/OL20736108W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Studies in Natural Products Chemistry');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Progress in inorganic chemistry', 'Progress in inorganic chemistry — Henry Taube, Stephen J. Lippard (1983). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL19169979W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL19169979W', 'https://covers.openlibrary.org/b/olid/OL19169979W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Progress in inorganic chemistry');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'A manual of elementary chemistry, theoretical and practical', 'A manual of elementary chemistry, theoretical and practical — George Fownes (1845). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL7585933W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL7585933W', 'https://covers.openlibrary.org/b/olid/OL7585933W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'A manual of elementary chemistry, theoretical and practical');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Sitzungsberichte der Philosophisch-historischen Classe', 'Sitzungsberichte der Philosophisch-historischen Classe — Kaiserlichen Akademie der Wissenschaften in Wien, Mathematisch-Naturwissenschaftliche Klasse (1848). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL15705000W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL15705000W', 'https://covers.openlibrary.org/b/olid/OL15705000W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Sitzungsberichte der Philosophisch-historischen Classe');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The chemical history of a candle', 'The chemical history of a candle — Michael Faraday (1894). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL15135728W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL15135728W', 'https://covers.openlibrary.org/b/olid/OL15135728W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The chemical history of a candle');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Course of six lectures on the chemical history of a candle', 'Course of six lectures on the chemical history of a candle — Michael Faraday, Crookes, William Sir (1861). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL2008500W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL2008500W', 'https://covers.openlibrary.org/b/olid/OL2008500W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Course of six lectures on the chemical history of a candle');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Introductory Chemistry', 'Introductory Chemistry — Steven S. Zumdahl (1990). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL529850W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL529850W', 'https://covers.openlibrary.org/b/olid/OL529850W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Introductory Chemistry');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Progress in Inorganic Chemistry', 'Progress in Inorganic Chemistry — Kenneth D. Karlin (2003). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL20438736W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL20438736W', 'https://covers.openlibrary.org/b/olid/OL20438736W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Progress in Inorganic Chemistry');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Independent Learning Project for Advanced Chemistry', 'Independent Learning Project for Advanced Chemistry — ILEA Chemistry Project Team (1983). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL9423827W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL9423827W', 'https://covers.openlibrary.org/b/olid/OL9423827W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Independent Learning Project for Advanced Chemistry');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Chemistry', 'Chemistry — James E. Brady, Frederick A. Senese (2006). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL29064256W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL29064256W', 'https://covers.openlibrary.org/b/olid/OL29064256W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Chemistry');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Reviews in computational chemistry', 'Reviews in computational chemistry — Kenny B. Lipkowitz, Thomas R. Cundari, Donald B. Boyd (2003). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL19899886W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL19899886W', 'https://covers.openlibrary.org/b/olid/OL19899886W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Reviews in computational chemistry');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Principles of chemistry', 'Principles of chemistry — Nivaldo J. Tro (2009). Chủ đề: Hoá học.

Nguồn chính thức: https://openlibrary.org/works/OL2739813W · Kiểm chứng: 2026-12-10', 'ebook', 'Hoá học', 'Trung cấp', 'https://openlibrary.org/works/OL2739813W', 'https://covers.openlibrary.org/b/olid/OL2739813W-M.jpg', ARRAY['chemistry', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Principles of chemistry');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Histoire naturelle', 'Histoire naturelle — Georges-Louis Leclerc, comte de Buffon, Georges Louis Leclerc De Buffon (1749). Chủ đề: Sinh học.

Nguồn chính thức: https://openlibrary.org/works/OL1356870W · Kiểm chứng: 2026-12-10', 'ebook', 'Sinh học', 'Trung cấp', 'https://openlibrary.org/works/OL1356870W', 'https://covers.openlibrary.org/b/olid/OL1356870W-M.jpg', ARRAY['biology', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Histoire naturelle');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'International Review of Cell and Molecular Biology', 'International Review of Cell and Molecular Biology — Kwang W. Jeon (2008). Chủ đề: Sinh học.

Nguồn chính thức: https://openlibrary.org/works/OL21015217W · Kiểm chứng: 2026-12-10', 'ebook', 'Sinh học', 'Trung cấp', 'https://openlibrary.org/works/OL21015217W', 'https://covers.openlibrary.org/b/olid/OL21015217W-M.jpg', ARRAY['biology', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'International Review of Cell and Molecular Biology');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Introduction to genetic analysis', 'Introduction to genetic analysis — Anthony J. F. Griffiths, Susan R. Wessler, Richard C. Lewontin, William M. Gelbart, David T. Suzuki, Jeffrey H. Miller (1993). Chủ đề: Sinh học.

Nguồn chính thức: https://openlibrary.org/works/OL18407621W · Kiểm chứng: 2026-12-10', 'ebook', 'Sinh học', 'Trung cấp', 'https://openlibrary.org/works/OL18407621W', 'https://covers.openlibrary.org/b/olid/OL18407621W-M.jpg', ARRAY['biology', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Introduction to genetic analysis');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Microbiology', 'Microbiology — Gerard J. Tortora, Berdell R. Funke, Christine L. Case (1982). Chủ đề: Sinh học.

Nguồn chính thức: https://openlibrary.org/works/OL1827302W · Kiểm chứng: 2026-12-10', 'ebook', 'Sinh học', 'Trung cấp', 'https://openlibrary.org/works/OL1827302W', 'https://covers.openlibrary.org/b/olid/OL1827302W-M.jpg', ARRAY['biology', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Microbiology');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The natural history of Selborne', 'The natural history of Selborne — Gilbert White (1789). Chủ đề: Sinh học.

Nguồn chính thức: https://openlibrary.org/works/OL1102661W · Kiểm chứng: 2026-12-10', 'ebook', 'Sinh học', 'Trung cấp', 'https://openlibrary.org/works/OL1102661W', 'https://covers.openlibrary.org/b/olid/OL1102661W-M.jpg', ARRAY['biology', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The natural history of Selborne');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Vestiges of the Natural History of Creation', 'Vestiges of the Natural History of Creation — Robert Chambers (1884). Chủ đề: Sinh học.

Nguồn chính thức: https://openlibrary.org/works/OL13086298W · Kiểm chứng: 2026-12-10', 'ebook', 'Sinh học', 'Trung cấp', 'https://openlibrary.org/works/OL13086298W', 'https://covers.openlibrary.org/b/olid/OL13086298W-M.jpg', ARRAY['biology', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Vestiges of the Natural History of Creation');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Inquiry into Life', 'Inquiry into Life — Sylvia S. Mader, Mader, MADER, Michael Windelspecht (1976). Chủ đề: Sinh học.

Nguồn chính thức: https://openlibrary.org/works/OL2657790W · Kiểm chứng: 2026-12-10', 'ebook', 'Sinh học', 'Trung cấp', 'https://openlibrary.org/works/OL2657790W', 'https://covers.openlibrary.org/b/olid/OL2657790W-M.jpg', ARRAY['biology', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Inquiry into Life');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Travels through the interior parts of North America, in the years 1766, 1767, and 1768', 'Travels through the interior parts of North America, in the years 1766, 1767, and 1768 — Jonathan Carver (1778). Chủ đề: Sinh học.

Nguồn chính thức: https://openlibrary.org/works/OL6900752W · Kiểm chứng: 2026-12-10', 'ebook', 'Sinh học', 'Trung cấp', 'https://openlibrary.org/works/OL6900752W', 'https://covers.openlibrary.org/b/olid/OL6900752W-M.jpg', ARRAY['biology', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Travels through the interior parts of North America, in the years 1766, 1767, and 1768');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Biology', 'Biology — Neil Alexander Campbell, Lawrence G. Mitchell, Jane B. Reece (1994). Chủ đề: Sinh học.

Nguồn chính thức: https://openlibrary.org/works/OL1983083W · Kiểm chứng: 2026-12-10', 'ebook', 'Sinh học', 'Trung cấp', 'https://openlibrary.org/works/OL1983083W', 'https://covers.openlibrary.org/b/olid/OL1983083W-M.jpg', ARRAY['biology', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Biology');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Systema naturae', 'Systema naturae — Carl Linnaeus (1748). Chủ đề: Sinh học.

Nguồn chính thức: https://openlibrary.org/works/OL1380461W · Kiểm chứng: 2026-12-10', 'ebook', 'Sinh học', 'Trung cấp', 'https://openlibrary.org/works/OL1380461W', 'https://covers.openlibrary.org/b/olid/OL1380461W-M.jpg', ARRAY['biology', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Systema naturae');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Advances in Medicine and Biology', 'Advances in Medicine and Biology — Leon V. Berhardt (2014). Chủ đề: Sinh học.

Nguồn chính thức: https://openlibrary.org/works/OL20323609W · Kiểm chứng: 2026-12-10', 'ebook', 'Sinh học', 'Trung cấp', 'https://openlibrary.org/works/OL20323609W', 'https://covers.openlibrary.org/b/olid/OL20323609W-M.jpg', ARRAY['biology', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Advances in Medicine and Biology');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Under the sea-wind', 'Under the sea-wind — Rachel Carson, C. M. Hebert (1941). Chủ đề: Sinh học.

Nguồn chính thức: https://openlibrary.org/works/OL1884868W · Kiểm chứng: 2026-12-10', 'ebook', 'Sinh học', 'Trung cấp', 'https://openlibrary.org/works/OL1884868W', 'https://covers.openlibrary.org/b/olid/OL1884868W-M.jpg', ARRAY['biology', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Under the sea-wind');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT '江苏省志', '江苏省志 — 江苏省地方志编纂委员会 (1994). Chủ đề: Sinh học.

Nguồn chính thức: https://openlibrary.org/works/OL42483810W · Kiểm chứng: 2026-12-10', 'ebook', 'Sinh học', 'Trung cấp', 'https://openlibrary.org/works/OL42483810W', 'https://covers.openlibrary.org/b/olid/OL42483810W-M.jpg', ARRAY['biology', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = '江苏省志');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Advances in virus research', 'Advances in virus research — Karl Maramorosch, Frederick A. Murphy (1986). Chủ đề: Sinh học.

Nguồn chính thức: https://openlibrary.org/works/OL24320233W · Kiểm chứng: 2026-12-10', 'ebook', 'Sinh học', 'Trung cấp', 'https://openlibrary.org/works/OL24320233W', 'https://covers.openlibrary.org/b/olid/OL24320233W-M.jpg', ARRAY['biology', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Advances in virus research');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Advances in Computers, Volume 49 (Advances in Computers)', 'Advances in Computers, Volume 49 (Advances in Computers) — Marvin V. Zelkowitz, Marshall C. Yovits (1995). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL7938163W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL7938163W', 'https://covers.openlibrary.org/b/olid/OL7938163W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Advances in Computers, Volume 49 (Advances in Computers)');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Job scheduling strategies for parallel processing', 'Job scheduling strategies for parallel processing — JSSPP''99 (1999 San Juan, P.R.), IPPS/SPDP ''98 Workshop (1998 Orlando, Fla.), IPPS ''97 Workshop (1997 Geneva, Switzerland), IPPS ''95 Workshop (1995 Santa Barbara, Calif.), IPPS ''96 Workshop (1996 Honol (1995). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL494717W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL494717W', 'https://covers.openlibrary.org/b/olid/OL494717W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Job scheduling strategies for parallel processing');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Transactions on Engineering Technologies', 'Transactions on Engineering Technologies — Sio-Iong Ao, Haeng Kon Kim, Oscar Castillo, Alan Hoi-shou Chan, Hideki Katagiri (2013). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL20667190W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL20667190W', 'https://covers.openlibrary.org/b/olid/OL20667190W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Transactions on Engineering Technologies');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Computational Linguistics and Intelligent Text Processing', 'Computational Linguistics and Intelligent Text Processing — Alexander Gelbukh (2003). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL19836244W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL19836244W', 'https://covers.openlibrary.org/b/olid/OL19836244W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Computational Linguistics and Intelligent Text Processing');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Pattern Recognition', 'Pattern Recognition — Cheng-Lin Liu (2012). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL19893748W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL19893748W', 'https://covers.openlibrary.org/b/olid/OL19893748W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Pattern Recognition');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Computer Concepts', 'Computer Concepts — June Jamrich Parsons, Dan Oja (1996). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL2373712W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL2373712W', 'https://covers.openlibrary.org/b/olid/OL2373712W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Computer Concepts');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Cooperative Design, Visualization, and Engineering', 'Cooperative Design, Visualization, and Engineering — Yuhua Luo (2004). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL19837955W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL19837955W', 'https://covers.openlibrary.org/b/olid/OL19837955W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Cooperative Design, Visualization, and Engineering');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Systems Analysis and Design', 'Systems Analysis and Design — Alan Dennis, Barbara Haley Wixom, David Tegarden, Roberta M. Roth (2000). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL5973035W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL5973035W', 'https://covers.openlibrary.org/b/olid/OL5973035W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Systems Analysis and Design');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Advances in visual computing', 'Advances in visual computing — George Bebis, Richard Boyle, Darko Koracin, Bahram Parvin (2005). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL16930512W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL16930512W', 'https://covers.openlibrary.org/b/olid/OL16930512W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Advances in visual computing');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'BTEC National for IT Practitioners', 'BTEC National for IT Practitioners — Sharon Yull (2008). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL21228441W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL21228441W', 'https://covers.openlibrary.org/b/olid/OL21228441W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'BTEC National for IT Practitioners');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Advances in Computers', 'Advances in Computers — Marshall C. Yovits (1971). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL9173509W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL9173509W', 'https://covers.openlibrary.org/b/olid/OL9173509W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Advances in Computers');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Java software solutions', 'Java software solutions — Lewis, John, John E. Lewis Ph. D., William Loftus (1997). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL94732W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL94732W', 'https://covers.openlibrary.org/b/olid/OL94732W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Java software solutions');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Computer Confluence', 'Computer Confluence — George Beekman, Linda Ericksen (1997). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL51556W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL51556W', 'https://covers.openlibrary.org/b/olid/OL51556W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Computer Confluence');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Linear Algebra with Applications', 'Linear Algebra with Applications — Gareth Williams (1984). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL258590W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL258590W', 'https://covers.openlibrary.org/b/olid/OL258590W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Linear Algebra with Applications');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Objects first with Java', 'Objects first with Java — David J. Barnes, Michael Kolling, David Barnes, Kolling Barnes, D. Barnes (2002). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL11967463W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL11967463W', 'https://covers.openlibrary.org/b/olid/OL11967463W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Objects first with Java');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Learning Python', 'Learning Python — Mark Lutz, David Ascher (1999). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL2784125W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL2784125W', 'https://covers.openlibrary.org/b/olid/OL2784125W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Learning Python');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Parallel Processing and Applied Mathematics', 'Parallel Processing and Applied Mathematics — Roman Wyrzykowski (2003). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL19893421W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL19893421W', 'https://covers.openlibrary.org/b/olid/OL19893421W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Parallel Processing and Applied Mathematics');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Invitation to Computer Science', 'Invitation to Computer Science — G. Michael Schneider, Judith L. Gersting, Judith Gersting (1995). Chủ đề: Khoa học máy tính.

Nguồn chính thức: https://openlibrary.org/works/OL1926026W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học máy tính', 'Trung cấp', 'https://openlibrary.org/works/OL1926026W', 'https://covers.openlibrary.org/b/olid/OL1926026W-M.jpg', ARRAY['computer_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Invitation to Computer Science');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Gödel, Escher, Bach', 'Gödel, Escher, Bach — Douglas R. Hofstadter (1979). Chủ đề: Trí tuệ nhân tạo.

Nguồn chính thức: https://openlibrary.org/works/OL716850W · Kiểm chứng: 2026-12-10', 'ebook', 'Trí tuệ nhân tạo', 'Nâng cao', 'https://openlibrary.org/works/OL716850W', 'https://covers.openlibrary.org/b/olid/OL716850W-M.jpg', ARRAY['artificial_intelligence', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Gödel, Escher, Bach');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Neural Information Processing', 'Neural Information Processing — Long Cheng, Andrew Chi Sing Leung, Seiichi Ozawa (2018). Chủ đề: Trí tuệ nhân tạo.

Nguồn chính thức: https://openlibrary.org/works/OL20809558W · Kiểm chứng: 2026-12-10', 'ebook', 'Trí tuệ nhân tạo', 'Nâng cao', 'https://openlibrary.org/works/OL20809558W', 'https://covers.openlibrary.org/b/olid/OL20809558W-M.jpg', ARRAY['artificial_intelligence', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Neural Information Processing');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Recent Advances in Computational Optimization', 'Recent Advances in Computational Optimization — Stefka Fidanova (2013). Chủ đề: Trí tuệ nhân tạo.

Nguồn chính thức: https://openlibrary.org/works/OL19898848W · Kiểm chứng: 2026-12-10', 'ebook', 'Trí tuệ nhân tạo', 'Nâng cao', 'https://openlibrary.org/works/OL19898848W', 'https://covers.openlibrary.org/b/olid/OL19898848W-M.jpg', ARRAY['artificial_intelligence', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Recent Advances in Computational Optimization');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Game Ai Pro 360', 'Game Ai Pro 360 — Steve Rabin (2019). Chủ đề: Trí tuệ nhân tạo.

Nguồn chính thức: https://openlibrary.org/works/OL21655116W · Kiểm chứng: 2026-12-10', 'ebook', 'Trí tuệ nhân tạo', 'Nâng cao', 'https://openlibrary.org/works/OL21655116W', 'https://covers.openlibrary.org/b/olid/OL21655116W-M.jpg', ARRAY['artificial_intelligence', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Game Ai Pro 360');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Philosophical Perspectives', 'Philosophical Perspectives — James E. Tomberlin (1987). Chủ đề: Trí tuệ nhân tạo.

Nguồn chính thức: https://openlibrary.org/works/OL8223863W · Kiểm chứng: 2026-12-10', 'ebook', 'Trí tuệ nhân tạo', 'Nâng cao', 'https://openlibrary.org/works/OL8223863W', 'https://covers.openlibrary.org/b/olid/OL8223863W-M.jpg', ARRAY['artificial_intelligence', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Philosophical Perspectives');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Advanced Computing and Systems for Security', 'Advanced Computing and Systems for Security — Rituparna Chaki, Agostino Cortesi, Khalid Saeed, Nabendu Chaki (2015). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL20730220W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL20730220W', 'https://covers.openlibrary.org/b/olid/OL20730220W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Advanced Computing and Systems for Security');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Advances in artificial intelligence', 'Advances in artificial intelligence — Canadian Society for Computational Studies of Intelligence. Conference (1996). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL1894140W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL1894140W', 'https://covers.openlibrary.org/b/olid/OL1894140W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Advances in artificial intelligence');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Machine Learning Paradigms', 'Machine Learning Paradigms — Aristomenis S. Lampropoulos, George A. Tsihrintzis (2015). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL20771039W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL20771039W', 'https://covers.openlibrary.org/b/olid/OL20771039W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Machine Learning Paradigms');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Machine Learning and Knowledge Discovery in Databases', 'Machine Learning and Knowledge Discovery in Databases — Albert Bifet, Michael May, Bianca Zadrozny, Ricard Gavalda, Dino Pedreschi (2015). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL25863177W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL25863177W', 'https://covers.openlibrary.org/b/olid/OL25863177W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Machine Learning and Knowledge Discovery in Databases');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'First Course in Machine Learning', 'First Course in Machine Learning — Simon Rogers, Mark Girolami (2011). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL21598239W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL21598239W', 'https://covers.openlibrary.org/b/olid/OL21598239W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'First Course in Machine Learning');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Introduction to machine learning with applications in information security', 'Introduction to machine learning with applications in information security — Mark Stamp (2017). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL19739974W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL19739974W', 'https://covers.openlibrary.org/b/olid/OL19739974W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Introduction to machine learning with applications in information security');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Perceptrons', 'Perceptrons — Marvin Minsky, Seymour Papert, Léon Bottou (1969). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL4981638W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL4981638W', 'https://covers.openlibrary.org/b/olid/OL4981638W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Perceptrons');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Machine learning', 'Machine learning — Stephen Marsland (2009). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL9767369W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL9767369W', 'https://covers.openlibrary.org/b/olid/OL9767369W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Machine learning');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Big Data, Data Mining, and Machine Learning', 'Big Data, Data Mining, and Machine Learning — Jared Dean (2014). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL21549757W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL21549757W', 'https://covers.openlibrary.org/b/olid/OL21549757W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Big Data, Data Mining, and Machine Learning');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Machine Learning', 'Machine Learning — Jason Bell (2014). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL20347411W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL20347411W', 'https://covers.openlibrary.org/b/olid/OL20347411W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Machine Learning');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Introduction to machine learning and bioinformatics', 'Introduction to machine learning and bioinformatics — Sushmita Mitra, Sujay Datta, Theodore Perkins, George Michailidis (2008). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL18567333W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL18567333W', 'https://covers.openlibrary.org/b/olid/OL18567333W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Introduction to machine learning and bioinformatics');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The Master Algorithm', 'The Master Algorithm — Pedro Domingos (2015). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL19663805W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL19663805W', 'https://covers.openlibrary.org/b/olid/OL19663805W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The Master Algorithm');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Encyclopedia of Data Science and Machine Learning', 'Encyclopedia of Data Science and Machine Learning — John Wang (2022). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL28839201W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL28839201W', 'https://covers.openlibrary.org/b/olid/OL28839201W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Encyclopedia of Data Science and Machine Learning');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Intelligent Sensor Networks', 'Intelligent Sensor Networks — Fei Hu, Qi Hao (2012). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL21250295W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL21250295W', 'https://covers.openlibrary.org/b/olid/OL21250295W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Intelligent Sensor Networks');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Maschinelles Lernen', 'Maschinelles Lernen — Ethem Alpaydin (2008). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL20981845W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL20981845W', 'https://covers.openlibrary.org/b/olid/OL20981845W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Maschinelles Lernen');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Machine Learning in Medical Imaging', 'Machine Learning in Medical Imaging — Luping Zhou, Li Wang, Qian Wang, Yinghuan Shi (2014). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL20684373W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL20684373W', 'https://covers.openlibrary.org/b/olid/OL20684373W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Machine Learning in Medical Imaging');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Reinforcement Learning', 'Reinforcement Learning — Richard S. Sutton (1992). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL19899345W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL19899345W', 'https://covers.openlibrary.org/b/olid/OL19899345W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Reinforcement Learning');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'KERNEL METHODS FOR PATTERN ANALYSIS', 'KERNEL METHODS FOR PATTERN ANALYSIS — JOHN SHAWE-TAYLOR, John Shawe-Taylor, Nello Cristianini (2004). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL13631988W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL13631988W', 'https://covers.openlibrary.org/b/olid/OL13631988W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'KERNEL METHODS FOR PATTERN ANALYSIS');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Natural Computing in Computational Finance', 'Natural Computing in Computational Finance — Anthony Brabazon (2008). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL16918858W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL16918858W', 'https://covers.openlibrary.org/b/olid/OL16918858W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Natural Computing in Computational Finance');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Evaluating Learning Algorithms', 'Evaluating Learning Algorithms — Nathalie Japkowicz (2011). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL16527532W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL16527532W', 'https://covers.openlibrary.org/b/olid/OL16527532W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Evaluating Learning Algorithms');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Machine-to-machine marketing (M3) via anonymous advertising apps anywhere anytime (A5)', 'Machine-to-machine marketing (M3) via anonymous advertising apps anywhere anytime (A5) — Jesus Mena (2012). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL16462005W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL16462005W', 'https://covers.openlibrary.org/b/olid/OL16462005W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Machine-to-machine marketing (M3) via anonymous advertising apps anywhere anytime (A5)');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Learning algorithms', 'Learning algorithms — P. Mars, Phil Mars, J. R. Chen, Raghunath Nambiar (1996). Chủ đề: Học máy.

Nguồn chính thức: https://openlibrary.org/works/OL3281639W · Kiểm chứng: 2026-12-10', 'ebook', 'Học máy', 'Nâng cao', 'https://openlibrary.org/works/OL3281639W', 'https://covers.openlibrary.org/b/olid/OL3281639W-M.jpg', ARRAY['machine_learning', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Learning algorithms');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Patient Equation', 'Patient Equation — Glen de Vries (2020). Chủ đề: Khoa học dữ liệu.

Nguồn chính thức: https://openlibrary.org/works/OL21334467W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học dữ liệu', 'Nâng cao', 'https://openlibrary.org/works/OL21334467W', 'https://covers.openlibrary.org/b/olid/OL21334467W-M.jpg', ARRAY['data_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Patient Equation');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Data Feminism', 'Data Feminism — Catherine D`ignazio, Lauren F. Klein (2020). Chủ đề: Khoa học dữ liệu.

Nguồn chính thức: https://openlibrary.org/works/OL20748410W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học dữ liệu', 'Nâng cao', 'https://openlibrary.org/works/OL20748410W', 'https://covers.openlibrary.org/b/olid/OL20748410W-M.jpg', ARRAY['data_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Data Feminism');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Dictionary of Distances', 'Dictionary of Distances — Michel M. Deza (2006). Chủ đề: Khoa học dữ liệu.

Nguồn chính thức: https://openlibrary.org/works/OL2661562W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học dữ liệu', 'Nâng cao', 'https://openlibrary.org/works/OL2661562W', 'https://covers.openlibrary.org/b/olid/OL2661562W-M.jpg', ARRAY['data_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Dictionary of Distances');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Data and Text Processing for Health and Life Sciences', 'Data and Text Processing for Health and Life Sciences — Francisco M Couto (2019). Chủ đề: Khoa học dữ liệu.

Nguồn chính thức: https://openlibrary.org/works/OL19793595W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học dữ liệu', 'Nâng cao', 'https://openlibrary.org/works/OL19793595W', 'https://covers.openlibrary.org/b/olid/OL19793595W-M.jpg', ARRAY['data_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Data and Text Processing for Health and Life Sciences');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Stock price analysis through Statistical and Data Science tools', 'Stock price analysis through Statistical and Data Science tools — Vinaitheerthan Renganathan (2021). Chủ đề: Khoa học dữ liệu.

Nguồn chính thức: https://openlibrary.org/works/OL26140180W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học dữ liệu', 'Nâng cao', 'https://openlibrary.org/works/OL26140180W', 'https://covers.openlibrary.org/b/olid/OL26140180W-M.jpg', ARRAY['data_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Stock price analysis through Statistical and Data Science tools');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Veri Biliminde R ile Veri Önişleme', 'Veri Biliminde R ile Veri Önişleme — Zeynel Cebeci (2020). Chủ đề: Khoa học dữ liệu.

Nguồn chính thức: https://openlibrary.org/works/OL28596019W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học dữ liệu', 'Nâng cao', 'https://openlibrary.org/works/OL28596019W', 'https://covers.openlibrary.org/b/olid/OL28596019W-M.jpg', ARRAY['data_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Veri Biliminde R ile Veri Önişleme');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The Big Book of Data Science Use Cases', 'The Big Book of Data Science Use Cases (2020). Chủ đề: Khoa học dữ liệu.

Nguồn chính thức: https://openlibrary.org/works/OL34731535W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học dữ liệu', 'Nâng cao', 'https://openlibrary.org/works/OL34731535W', 'https://covers.openlibrary.org/b/olid/OL34731535W-M.jpg', ARRAY['data_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The Big Book of Data Science Use Cases');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Before Machine Learning Volume 1 - Linear Algebra for A.I', 'Before Machine Learning Volume 1 - Linear Algebra for A.I — Jorge Brasil (2024). Chủ đề: Khoa học dữ liệu.

Nguồn chính thức: https://openlibrary.org/works/OL42871266W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học dữ liệu', 'Nâng cao', 'https://openlibrary.org/works/OL42871266W', 'https://covers.openlibrary.org/b/olid/OL42871266W-M.jpg', ARRAY['data_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Before Machine Learning Volume 1 - Linear Algebra for A.I');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Data Science', 'Data Science — Chantal D. Larose, Daniel T. Larose (2019). Chủ đề: Khoa học dữ liệu.

Nguồn chính thức: https://openlibrary.org/works/OL20659898W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học dữ liệu', 'Nâng cao', 'https://openlibrary.org/works/OL20659898W', 'https://covers.openlibrary.org/b/olid/OL20659898W-M.jpg', ARRAY['data_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Data Science');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'An Introduction to Data', 'An Introduction to Data — Francesco Corea (2018). Chủ đề: Khoa học dữ liệu.

Nguồn chính thức: https://openlibrary.org/works/OL20523315W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học dữ liệu', 'Nâng cao', 'https://openlibrary.org/works/OL20523315W', 'https://covers.openlibrary.org/b/olid/OL20523315W-M.jpg', ARRAY['data_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'An Introduction to Data');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Data Science at the Command Line', 'Data Science at the Command Line — Jeroen Janssens (2014). Chủ đề: Khoa học dữ liệu.

Nguồn chính thức: https://openlibrary.org/works/OL17858988W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học dữ liệu', 'Nâng cao', 'https://openlibrary.org/works/OL17858988W', 'https://covers.openlibrary.org/b/olid/OL17858988W-M.jpg', ARRAY['data_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Data Science at the Command Line');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Programming Skills for Data Science', 'Programming Skills for Data Science — Michael Freeman, Joel Ross (2018). Chủ đề: Khoa học dữ liệu.

Nguồn chính thức: https://openlibrary.org/works/OL20168450W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học dữ liệu', 'Nâng cao', 'https://openlibrary.org/works/OL20168450W', 'https://covers.openlibrary.org/b/olid/OL20168450W-M.jpg', ARRAY['data_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Programming Skills for Data Science');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Entrepreneurship der Zukunft', 'Entrepreneurship der Zukunft — Lars Heim, Sebastian Gerth (2023). Chủ đề: Khoa học dữ liệu.

Nguồn chính thức: https://openlibrary.org/works/OL35673101W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học dữ liệu', 'Nâng cao', 'https://openlibrary.org/works/OL35673101W', 'https://covers.openlibrary.org/b/olid/OL35673101W-M.jpg', ARRAY['data_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Entrepreneurship der Zukunft');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Quantum AI', 'Quantum AI (2026). Chủ đề: Khoa học dữ liệu.

Nguồn chính thức: https://openlibrary.org/works/OL45543183W · Kiểm chứng: 2026-12-10', 'ebook', 'Khoa học dữ liệu', 'Nâng cao', 'https://openlibrary.org/works/OL45543183W', 'https://covers.openlibrary.org/b/olid/OL45543183W-M.jpg', ARRAY['data_science', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Quantum AI');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Leonardo', 'Leonardo — Leonardo da Vinci, Kunster, Erfinder, Wissenschaftler, Michael Desmond, Carlo Pedretti (1946). Chủ đề: Kỹ thuật.

Nguồn chính thức: https://openlibrary.org/works/OL695408W · Kiểm chứng: 2026-12-10', 'ebook', 'Kỹ thuật', 'Trung cấp', 'https://openlibrary.org/works/OL695408W', 'https://covers.openlibrary.org/b/olid/OL695408W-M.jpg', ARRAY['engineering', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Leonardo');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Engineering Mechanics, Statics & Dynamics', 'Engineering Mechanics, Statics & Dynamics — R. C. Hibbeler (1974). Chủ đề: Kỹ thuật.

Nguồn chính thức: https://openlibrary.org/works/OL1865037W · Kiểm chứng: 2026-12-10', 'ebook', 'Kỹ thuật', 'Trung cấp', 'https://openlibrary.org/works/OL1865037W', 'https://covers.openlibrary.org/b/olid/OL1865037W-M.jpg', ARRAY['engineering', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Engineering Mechanics, Statics & Dynamics');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'New Publications for Architecture Libraries', 'New Publications for Architecture Libraries — Mary Vance (1982). Chủ đề: Kỹ thuật.

Nguồn chính thức: https://openlibrary.org/works/OL4736997W · Kiểm chứng: 2026-12-10', 'ebook', 'Kỹ thuật', 'Trung cấp', 'https://openlibrary.org/works/OL4736997W', 'https://covers.openlibrary.org/b/olid/OL4736997W-M.jpg', ARRAY['engineering', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'New Publications for Architecture Libraries');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Contracts and Specifications', 'Contracts and Specifications — City of Athens Public Works Department (1954). Chủ đề: Kỹ thuật.

Nguồn chính thức: https://openlibrary.org/works/OL43159409W · Kiểm chứng: 2026-12-10', 'ebook', 'Kỹ thuật', 'Trung cấp', 'https://openlibrary.org/works/OL43159409W', 'https://covers.openlibrary.org/b/olid/OL43159409W-M.jpg', ARRAY['engineering', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Contracts and Specifications');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Machinerys Handbook', 'Machinerys Handbook — Erik Oberg, E. Oberg, F.D. Jones, Christopher McCauley, Franklin Day Jones, Holbrook L. Horton, Henry H. Ryffel, Ricardo Heald, Robert Green (1943). Chủ đề: Kỹ thuật.

Nguồn chính thức: https://openlibrary.org/works/OL7707183W · Kiểm chứng: 2026-12-10', 'ebook', 'Kỹ thuật', 'Trung cấp', 'https://openlibrary.org/works/OL7707183W', 'https://covers.openlibrary.org/b/olid/OL7707183W-M.jpg', ARRAY['engineering', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Machinerys Handbook');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'eWork and eBusiness in Architecture, Engineering and Construction', 'eWork and eBusiness in Architecture, Engineering and Construction — Manuel Martinez, Raimar Scherer (2004). Chủ đề: Kỹ thuật.

Nguồn chính thức: https://openlibrary.org/works/OL21232215W · Kiểm chứng: 2026-12-10', 'ebook', 'Kỹ thuật', 'Trung cấp', 'https://openlibrary.org/works/OL21232215W', 'https://covers.openlibrary.org/b/olid/OL21232215W-M.jpg', ARRAY['engineering', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'eWork and eBusiness in Architecture, Engineering and Construction');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Advanced Intelligent Computing Technology and Applications', 'Advanced Intelligent Computing Technology and Applications — De-Shuang Huang, Prashan Premaratne, Baohua Jin, Boyang Qu, Kang-Hyun Jo (2023). Chủ đề: Kỹ thuật.

Nguồn chính thức: https://openlibrary.org/works/OL36040817W · Kiểm chứng: 2026-12-10', 'ebook', 'Kỹ thuật', 'Trung cấp', 'https://openlibrary.org/works/OL36040817W', 'https://covers.openlibrary.org/b/olid/OL36040817W-M.jpg', ARRAY['engineering', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Advanced Intelligent Computing Technology and Applications');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Lives of the engineers', 'Lives of the engineers — Samuel Smiles (1861). Chủ đề: Kỹ thuật.

Nguồn chính thức: https://openlibrary.org/works/OL2321833W · Kiểm chứng: 2026-12-10', 'ebook', 'Kỹ thuật', 'Trung cấp', 'https://openlibrary.org/works/OL2321833W', 'https://covers.openlibrary.org/b/olid/OL2321833W-M.jpg', ARRAY['engineering', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Lives of the engineers');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Handbook of engineering fundamentals', 'Handbook of engineering fundamentals — Ovid W. Eshbach, Byron D. Tapley (1936). Chủ đề: Kỹ thuật.

Nguồn chính thức: https://openlibrary.org/works/OL4632422W · Kiểm chứng: 2026-12-10', 'ebook', 'Kỹ thuật', 'Trung cấp', 'https://openlibrary.org/works/OL4632422W', 'https://covers.openlibrary.org/b/olid/OL4632422W-M.jpg', ARRAY['engineering', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Handbook of engineering fundamentals');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Bridge engineering handbook', 'Bridge engineering handbook — Wai-Kai Chen, Lian Duan (1999). Chủ đề: Kỹ thuật.

Nguồn chính thức: https://openlibrary.org/works/OL19323086W · Kiểm chứng: 2026-12-10', 'ebook', 'Kỹ thuật', 'Trung cấp', 'https://openlibrary.org/works/OL19323086W', 'https://covers.openlibrary.org/b/olid/OL19323086W-M.jpg', ARRAY['engineering', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Bridge engineering handbook');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Report by H.M. Inspectors', 'Report by H.M. Inspectors — Great Britain. Welsh Office. Education Department. Inspectorate. (1992). Chủ đề: Kỹ thuật.

Nguồn chính thức: https://openlibrary.org/works/OL10859101W · Kiểm chứng: 2026-12-10', 'ebook', 'Kỹ thuật', 'Trung cấp', 'https://openlibrary.org/works/OL10859101W', 'https://covers.openlibrary.org/b/olid/OL10859101W-M.jpg', ARRAY['engineering', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Report by H.M. Inspectors');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Engineering mechanics', 'Engineering mechanics — A. Bedford, Anthony Bedford, Wallace T. Fowler, Anthony M Bedford, Wallace Fowler (1998). Chủ đề: Kỹ thuật.

Nguồn chính thức: https://openlibrary.org/works/OL1698695W · Kiểm chứng: 2026-12-10', 'ebook', 'Kỹ thuật', 'Trung cấp', 'https://openlibrary.org/works/OL1698695W', 'https://covers.openlibrary.org/b/olid/OL1698695W-M.jpg', ARRAY['engineering', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Engineering mechanics');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Introduction to electric circuits', 'Introduction to electric circuits — Herbert W. Jackson, Dale Temple, Brian E. Kelly (1959). Chủ đề: Kỹ thuật.

Nguồn chính thức: https://openlibrary.org/works/OL4170401W · Kiểm chứng: 2026-12-10', 'ebook', 'Kỹ thuật', 'Trung cấp', 'https://openlibrary.org/works/OL4170401W', 'https://covers.openlibrary.org/b/olid/OL4170401W-M.jpg', ARRAY['engineering', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Introduction to electric circuits');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Women and economics', 'Women and economics — Charlotte Perkins Gilman, Tushar Lohia, Michael S. Kimmel, Amy Aronson, Marie Stritt, Aletta H. Jacobs (1898). Chủ đề: Kinh tế.

Nguồn chính thức: https://openlibrary.org/works/OL2772026W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh tế', 'Trung cấp', 'https://openlibrary.org/works/OL2772026W', 'https://covers.openlibrary.org/b/olid/OL2772026W-M.jpg', ARRAY['economics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Women and economics');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Du contrat social', 'Du contrat social — Jean-Jacques Rousseau (1762). Chủ đề: Kinh tế.

Nguồn chính thức: https://openlibrary.org/works/OL80609W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh tế', 'Trung cấp', 'https://openlibrary.org/works/OL80609W', 'https://covers.openlibrary.org/b/olid/OL80609W-M.jpg', ARRAY['economics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Du contrat social');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Das Kapital', 'Das Kapital — Karl Marx (1867). Chủ đề: Kinh tế.

Nguồn chính thức: https://openlibrary.org/works/OL628450W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh tế', 'Trung cấp', 'https://openlibrary.org/works/OL628450W', 'https://covers.openlibrary.org/b/olid/OL628450W-M.jpg', ARRAY['economics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Das Kapital');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Sesame and Lilies, three lectures', 'Sesame and Lilies, three lectures — John Ruskin, Jhon Rusin (1800). Chủ đề: Kinh tế.

Nguồn chính thức: https://openlibrary.org/works/OL88547W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh tế', 'Trung cấp', 'https://openlibrary.org/works/OL88547W', 'https://covers.openlibrary.org/b/olid/OL88547W-M.jpg', ARRAY['economics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Sesame and Lilies, three lectures');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT '1st Report [Session 1993-94]', '1st Report [Session 1993-94] — Rand McNally (1983). Chủ đề: Kinh tế.

Nguồn chính thức: https://openlibrary.org/works/OL14903351W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh tế', 'Trung cấp', 'https://openlibrary.org/works/OL14903351W', 'https://covers.openlibrary.org/b/olid/OL14903351W-M.jpg', ARRAY['economics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = '1st Report [Session 1993-94]');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Principles of Political Economy', 'Principles of Political Economy — John Stuart Mill (1848). Chủ đề: Kinh tế.

Nguồn chính thức: https://openlibrary.org/works/OL1068184W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh tế', 'Trung cấp', 'https://openlibrary.org/works/OL1068184W', 'https://covers.openlibrary.org/b/olid/OL1068184W-M.jpg', ARRAY['economics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Principles of Political Economy');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Reconfigurable Processor Array A Bit Sliced Parallel Computer (USA)', 'Reconfigurable Processor Array A Bit Sliced Parallel Computer (USA) — A. Rushton (1986). Chủ đề: Kinh tế.

Nguồn chính thức: https://openlibrary.org/works/OL2829091W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh tế', 'Trung cấp', 'https://openlibrary.org/works/OL2829091W', 'https://covers.openlibrary.org/b/olid/OL2829091W-M.jpg', ARRAY['economics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Reconfigurable Processor Array A Bit Sliced Parallel Computer (USA)');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The elements of drawing', 'The elements of drawing — John Ruskin (1819). Chủ đề: Kinh tế.

Nguồn chính thức: https://openlibrary.org/works/OL88631W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh tế', 'Trung cấp', 'https://openlibrary.org/works/OL88631W', 'https://covers.openlibrary.org/b/olid/OL88631W-M.jpg', ARRAY['economics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The elements of drawing');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Religion and the Rise of Capitalism', 'Religion and the Rise of Capitalism — Richard H. Tawney (1926). Chủ đề: Kinh tế.

Nguồn chính thức: https://openlibrary.org/works/OL1837214W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh tế', 'Trung cấp', 'https://openlibrary.org/works/OL1837214W', 'https://covers.openlibrary.org/b/olid/OL1837214W-M.jpg', ARRAY['economics', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Religion and the Rise of Capitalism');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Think and Grow Rich', 'Think and Grow Rich — Napoleon Hill (1937). Chủ đề: Kinh doanh.

Nguồn chính thức: https://openlibrary.org/works/OL527464W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh doanh', 'Cơ bản', 'https://openlibrary.org/works/OL527464W', 'https://covers.openlibrary.org/b/olid/OL527464W-M.jpg', ARRAY['business', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Think and Grow Rich');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT '[Relief of C. J. Baronett.]', '[Relief of C. J. Baronett.] — United States. Congress. Senate. Committee on Territories (1863). Chủ đề: Kinh doanh.

Nguồn chính thức: https://openlibrary.org/works/OL11114078W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh doanh', 'Cơ bản', 'https://openlibrary.org/works/OL11114078W', 'https://covers.openlibrary.org/b/olid/OL11114078W-M.jpg', ARRAY['business', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = '[Relief of C. J. Baronett.]');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The mis-education of the Negro', 'The mis-education of the Negro — Carter Godwin Woodson, George G.M. James (1933). Chủ đề: Kinh doanh.

Nguồn chính thức: https://openlibrary.org/works/OL48136W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh doanh', 'Cơ bản', 'https://openlibrary.org/works/OL48136W', 'https://covers.openlibrary.org/b/olid/OL48136W-M.jpg', ARRAY['business', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The mis-education of the Negro');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Collins Robert French English Dictionary', 'Collins Robert French English Dictionary — Beryl T. Atkins, HarperCollins, Alain Duval, Robert Collins - undifferentiated, Collectif, Robert Staff, Frances Ilingworth, Collins-Robert, Collins Robert Staff, Staff of Dictionnaires Robert, Rosema (1978). Chủ đề: Kinh doanh.

Nguồn chính thức: https://openlibrary.org/works/OL259619W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh doanh', 'Cơ bản', 'https://openlibrary.org/works/OL259619W', 'https://covers.openlibrary.org/b/olid/OL259619W-M.jpg', ARRAY['business', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Collins Robert French English Dictionary');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Accounting Principles', 'Accounting Principles — Jerry J. Weygandt (1987). Chủ đề: Kinh doanh.

Nguồn chính thức: https://openlibrary.org/works/OL1881226W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh doanh', 'Cơ bản', 'https://openlibrary.org/works/OL1881226W', 'https://covers.openlibrary.org/b/olid/OL1881226W-M.jpg', ARRAY['business', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Accounting Principles');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The 7 Habits of Highly Effective People', 'The 7 Habits of Highly Effective People — Stephen R. Covey (1989). Chủ đề: Kinh doanh.

Nguồn chính thức: https://openlibrary.org/works/OL2629977W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh doanh', 'Cơ bản', 'https://openlibrary.org/works/OL2629977W', 'https://covers.openlibrary.org/b/olid/OL2629977W-M.jpg', ARRAY['business', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The 7 Habits of Highly Effective People');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Sixteenth census of the United States', 'Sixteenth census of the United States — United States. Bureau of the Census (1900). Chủ đề: Kinh doanh.

Nguồn chính thức: https://openlibrary.org/works/OL1369822W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh doanh', 'Cơ bản', 'https://openlibrary.org/works/OL1369822W', 'https://covers.openlibrary.org/b/olid/OL1369822W-M.jpg', ARRAY['business', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Sixteenth census of the United States');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT '[To promote education of the blind.]', '[To promote education of the blind.] — United States. Congress. Senate. Committee on Education and Labor. (1870). Chủ đề: Kinh doanh.

Nguồn chính thức: https://openlibrary.org/works/OL11316174W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh doanh', 'Cơ bản', 'https://openlibrary.org/works/OL11316174W', 'https://covers.openlibrary.org/b/olid/OL11316174W-M.jpg', ARRAY['business', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = '[To promote education of the blind.]');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Eat That Frog! 21 Great Ways to Stop Procrastinating and Get More Done in Less Time', 'Eat That Frog! 21 Great Ways to Stop Procrastinating and Get More Done in Less Time — Brian Tracy (2001). Chủ đề: Kinh doanh.

Nguồn chính thức: https://openlibrary.org/works/OL2392324W · Kiểm chứng: 2026-12-10', 'ebook', 'Kinh doanh', 'Cơ bản', 'https://openlibrary.org/works/OL2392324W', 'https://covers.openlibrary.org/b/olid/OL2392324W-M.jpg', ARRAY['business', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Eat That Frog! 21 Great Ways to Stop Procrastinating and Get More Done in Less Time');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Houghton Mifflin Science California', 'Houghton Mifflin Science California — Houghton Mifflin Company Staff (2006). Chủ đề: Ngôn ngữ.

Nguồn chính thức: https://openlibrary.org/works/OL27468204W · Kiểm chứng: 2026-12-10', 'ebook', 'Ngôn ngữ', 'Cơ bản', 'https://openlibrary.org/works/OL27468204W', 'https://covers.openlibrary.org/b/olid/OL27468204W-M.jpg', ARRAY['language_arts', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Houghton Mifflin Science California');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The Little, Brown handbook', 'The Little, Brown handbook — H. Ramsey Fowler, Jane E. Aaron, Robert A. Schwegler, Michael Greer, Christopher Busiel, Thomas Maeglin, Murray McArthur (1969). Chủ đề: Ngôn ngữ.

Nguồn chính thức: https://openlibrary.org/works/OL2654320W · Kiểm chứng: 2026-12-10', 'ebook', 'Ngôn ngữ', 'Cơ bản', 'https://openlibrary.org/works/OL2654320W', 'https://covers.openlibrary.org/b/olid/OL2654320W-M.jpg', ARRAY['language_arts', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The Little, Brown handbook');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Supplement', 'Supplement — Pearson (2003). Chủ đề: Ngôn ngữ.

Nguồn chính thức: https://openlibrary.org/works/OL209286W · Kiểm chứng: 2026-12-10', 'ebook', 'Ngôn ngữ', 'Cơ bản', 'https://openlibrary.org/works/OL209286W', 'https://covers.openlibrary.org/b/olid/OL209286W-M.jpg', ARRAY['language_arts', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Supplement');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Success with OAS', 'Success with OAS — Alpha Plus Educational Systems (2024). Chủ đề: Ngôn ngữ.

Nguồn chính thức: https://openlibrary.org/works/OL37980047W · Kiểm chứng: 2026-12-10', 'ebook', 'Ngôn ngữ', 'Cơ bản', 'https://openlibrary.org/works/OL37980047W', 'https://covers.openlibrary.org/b/olid/OL37980047W-M.jpg', ARRAY['language_arts', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Success with OAS');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Houghton Mifflin Teacher''s Book', 'Houghton Mifflin Teacher''s Book — Houghton Mifflin Company (1990). Chủ đề: Ngôn ngữ.

Nguồn chính thức: https://openlibrary.org/works/OL1503334W · Kiểm chứng: 2026-12-10', 'ebook', 'Ngôn ngữ', 'Cơ bản', 'https://openlibrary.org/works/OL1503334W', 'https://covers.openlibrary.org/b/olid/OL1503334W-M.jpg', ARRAY['language_arts', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Houghton Mifflin Teacher''s Book');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'LTI. Notizbuch eines Philologen', 'LTI. Notizbuch eines Philologen — Victor Klemperer (1947). Chủ đề: Ngôn ngữ.

Nguồn chính thức: https://openlibrary.org/works/OL801421W · Kiểm chứng: 2026-12-10', 'ebook', 'Ngôn ngữ', 'Cơ bản', 'https://openlibrary.org/works/OL801421W', 'https://covers.openlibrary.org/b/olid/OL801421W-M.jpg', ARRAY['language_arts', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'LTI. Notizbuch eines Philologen');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Elements of Style', 'Elements of Style — William Strunk, Jr. (2016). Chủ đề: Ngôn ngữ.

Nguồn chính thức: https://openlibrary.org/works/OL36393774W · Kiểm chứng: 2026-12-10', 'ebook', 'Ngôn ngữ', 'Cơ bản', 'https://openlibrary.org/works/OL36393774W', 'https://covers.openlibrary.org/b/olid/OL36393774W-M.jpg', ARRAY['language_arts', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Elements of Style');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The Devotional Bible for Dads', 'The Devotional Bible for Dads — Bible (1200). Chủ đề: Lịch sử.

Nguồn chính thức: https://openlibrary.org/works/OL17732W · Kiểm chứng: 2026-12-10', 'ebook', 'Lịch sử', 'Cơ bản', 'https://openlibrary.org/works/OL17732W', 'https://covers.openlibrary.org/b/olid/OL17732W-M.jpg', ARRAY['history', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The Devotional Bible for Dads');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Naturalis historia', 'Naturalis historia — Pliny the Elder (1469). Chủ đề: Địa lý.

Nguồn chính thức: https://openlibrary.org/works/OL1257866W · Kiểm chứng: 2026-12-10', 'ebook', 'Địa lý', 'Cơ bản', 'https://openlibrary.org/works/OL1257866W', 'https://covers.openlibrary.org/b/olid/OL1257866W-M.jpg', ARRAY['geography', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Naturalis historia');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'An history of the earth, and animated nature', 'An history of the earth, and animated nature — Oliver Goldsmith (1774). Chủ đề: Địa lý.

Nguồn chính thức: https://openlibrary.org/works/OL18010098W · Kiểm chứng: 2026-12-10', 'ebook', 'Địa lý', 'Cơ bản', 'https://openlibrary.org/works/OL18010098W', 'https://covers.openlibrary.org/b/olid/OL18010098W-M.jpg', ARRAY['geography', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'An history of the earth, and animated nature');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Geographia', 'Geographia — Ptolemy (1478). Chủ đề: Địa lý.

Nguồn chính thức: https://openlibrary.org/works/OL158184W · Kiểm chứng: 2026-12-10', 'ebook', 'Địa lý', 'Cơ bản', 'https://openlibrary.org/works/OL158184W', 'https://covers.openlibrary.org/b/olid/OL158184W-M.jpg', ARRAY['geography', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Geographia');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'A new geographical, historical, and commercial grammar, and present state of the several kingdoms of the world ..', 'A new geographical, historical, and commercial grammar, and present state of the several kingdoms of the world .. — Guthrie, William, John Knox, James Ferguson (1770). Chủ đề: Địa lý.

Nguồn chính thức: https://openlibrary.org/works/OL4942958W · Kiểm chứng: 2026-12-10', 'ebook', 'Địa lý', 'Cơ bản', 'https://openlibrary.org/works/OL4942958W', 'https://covers.openlibrary.org/b/olid/OL4942958W-M.jpg', ARRAY['geography', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'A new geographical, historical, and commercial grammar, and present state of the several kingdoms of the world ..');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The land and the book, or, Biblical illustrations drawn from the manners and customs, the scenes and scenery of the Holy Land', 'The land and the book, or, Biblical illustrations drawn from the manners and customs, the scenes and scenery of the Holy Land — William M. Thomson (1859). Chủ đề: Địa lý.

Nguồn chính thức: https://openlibrary.org/works/OL231799W · Kiểm chứng: 2026-12-10', 'ebook', 'Địa lý', 'Cơ bản', 'https://openlibrary.org/works/OL231799W', 'https://covers.openlibrary.org/b/olid/OL231799W-M.jpg', ARRAY['geography', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The land and the book, or, Biblical illustrations drawn from the manners and customs, the scenes and scenery of the Holy Land');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Geography', 'Geography — Strabo, François Lasserre (1480). Chủ đề: Địa lý.

Nguồn chính thức: https://openlibrary.org/works/OL3822144W · Kiểm chứng: 2026-12-10', 'ebook', 'Địa lý', 'Cơ bản', 'https://openlibrary.org/works/OL3822144W', 'https://covers.openlibrary.org/b/olid/OL3822144W-M.jpg', ARRAY['geography', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Geography');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Geographers', 'Geographers — T. W. Freeman (1979). Chủ đề: Địa lý.

Nguồn chính thức: https://openlibrary.org/works/OL9424287W · Kiểm chứng: 2026-12-10', 'ebook', 'Địa lý', 'Cơ bản', 'https://openlibrary.org/works/OL9424287W', 'https://covers.openlibrary.org/b/olid/OL9424287W-M.jpg', ARRAY['geography', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Geographers');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'History & Geography', 'History & Geography — Alan Christopherson (1994). Chủ đề: Địa lý.

Nguồn chính thức: https://openlibrary.org/works/OL16060575W · Kiểm chứng: 2026-12-10', 'ebook', 'Địa lý', 'Cơ bản', 'https://openlibrary.org/works/OL16060575W', 'https://covers.openlibrary.org/b/olid/OL16060575W-M.jpg', ARRAY['geography', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'History & Geography');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Imperialism [and] Social classes; two essays', 'Imperialism [and] Social classes; two essays — Joseph Alois Schumpeter (1951). Chủ đề: Địa lý.

Nguồn chính thức: https://openlibrary.org/works/OL1295306W · Kiểm chứng: 2026-12-10', 'ebook', 'Địa lý', 'Cơ bản', 'https://openlibrary.org/works/OL1295306W', 'https://covers.openlibrary.org/b/olid/OL1295306W-M.jpg', ARRAY['geography', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Imperialism [and] Social classes; two essays');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'A New Voyage Round the World', 'A New Voyage Round the World — William Dampier, Nicholas Thomas (1697). Chủ đề: Địa lý.

Nguồn chính thức: https://openlibrary.org/works/OL4570671W · Kiểm chứng: 2026-12-10', 'ebook', 'Địa lý', 'Cơ bản', 'https://openlibrary.org/works/OL4570671W', 'https://covers.openlibrary.org/b/olid/OL4570671W-M.jpg', ARRAY['geography', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'A New Voyage Round the World');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The Geography of Strabo', 'The Geography of Strabo — Strabo (1854). Chủ đề: Địa lý.

Nguồn chính thức: https://openlibrary.org/works/OL15310544W · Kiểm chứng: 2026-12-10', 'ebook', 'Địa lý', 'Cơ bản', 'https://openlibrary.org/works/OL15310544W', 'https://covers.openlibrary.org/b/olid/OL15310544W-M.jpg', ARRAY['geography', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The Geography of Strabo');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Biogeography', 'Biogeography — C. Barry Cox, Peter Dale Moore, Richard J. Ladle (1973). Chủ đề: Địa lý.

Nguồn chính thức: https://openlibrary.org/works/OL4304429W · Kiểm chứng: 2026-12-10', 'ebook', 'Địa lý', 'Cơ bản', 'https://openlibrary.org/works/OL4304429W', 'https://covers.openlibrary.org/b/olid/OL4304429W-M.jpg', ARRAY['geography', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Biogeography');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT '福建省志', '福建省志 — Fujian Sheng di fang zhi bian zuan wei yuan hui (1996). Chủ đề: Địa lý.

Nguồn chính thức: https://openlibrary.org/works/OL35610989W · Kiểm chứng: 2026-12-10', 'ebook', 'Địa lý', 'Cơ bản', 'https://openlibrary.org/works/OL35610989W', 'https://covers.openlibrary.org/b/olid/OL35610989W-M.jpg', ARRAY['geography', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = '福建省志');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'A short but comprehensive system of the geography of the world', 'A short but comprehensive system of the geography of the world — Nathaniel Dwight (1795). Chủ đề: Địa lý.

Nguồn chính thức: https://openlibrary.org/works/OL7559567W · Kiểm chứng: 2026-12-10', 'ebook', 'Địa lý', 'Cơ bản', 'https://openlibrary.org/works/OL7559567W', 'https://covers.openlibrary.org/b/olid/OL7559567W-M.jpg', ARRAY['geography', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'A short but comprehensive system of the geography of the world');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The forest and the sea', 'The forest and the sea — Marston Bates (1960). Chủ đề: Môi trường.

Nguồn chính thức: https://openlibrary.org/works/OL4446615W · Kiểm chứng: 2026-12-10', 'ebook', 'Môi trường', 'Trung cấp', 'https://openlibrary.org/works/OL4446615W', 'https://covers.openlibrary.org/b/olid/OL4446615W-M.jpg', ARRAY['environment', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The forest and the sea');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Living in the environment', 'Living in the environment — G. Tyler Miller (1974). Chủ đề: Môi trường.

Nguồn chính thức: https://openlibrary.org/works/OL66394W · Kiểm chứng: 2026-12-10', 'ebook', 'Môi trường', 'Trung cấp', 'https://openlibrary.org/works/OL66394W', 'https://covers.openlibrary.org/b/olid/OL66394W-M.jpg', ARRAY['environment', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Living in the environment');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Civilization and climate', 'Civilization and climate — Huntington, Ellsworth (1915). Chủ đề: Môi trường.

Nguồn chính thức: https://openlibrary.org/works/OL6415084W · Kiểm chứng: 2026-12-10', 'ebook', 'Môi trường', 'Trung cấp', 'https://openlibrary.org/works/OL6415084W', 'https://covers.openlibrary.org/b/olid/OL6415084W-M.jpg', ARRAY['environment', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Civilization and climate');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The Image of the City', 'The Image of the City — Kevin Lynch (1960). Chủ đề: Môi trường.

Nguồn chính thức: https://openlibrary.org/works/OL4477193W · Kiểm chứng: 2026-12-10', 'ebook', 'Môi trường', 'Trung cấp', 'https://openlibrary.org/works/OL4477193W', 'https://covers.openlibrary.org/b/olid/OL4477193W-M.jpg', ARRAY['environment', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The Image of the City');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Reviews of Environmental Contamination and Toxicology', 'Reviews of Environmental Contamination and Toxicology — David M. Whitacre (2011). Chủ đề: Môi trường.

Nguồn chính thức: https://openlibrary.org/works/OL20871531W · Kiểm chứng: 2026-12-10', 'ebook', 'Môi trường', 'Trung cấp', 'https://openlibrary.org/works/OL20871531W', 'https://covers.openlibrary.org/b/olid/OL20871531W-M.jpg', ARRAY['environment', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Reviews of Environmental Contamination and Toxicology');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Beyond the melting pot', 'Beyond the melting pot — Nathan Glazer (1963). Chủ đề: Môi trường.

Nguồn chính thức: https://openlibrary.org/works/OL3337921W · Kiểm chứng: 2026-12-10', 'ebook', 'Môi trường', 'Trung cấp', 'https://openlibrary.org/works/OL3337921W', 'https://covers.openlibrary.org/b/olid/OL3337921W-M.jpg', ARRAY['environment', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Beyond the melting pot');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The fatal impact', 'The fatal impact — Alan Moorehead (1966). Chủ đề: Môi trường.

Nguồn chính thức: https://openlibrary.org/works/OL1581732W · Kiểm chứng: 2026-12-10', 'ebook', 'Môi trường', 'Trung cấp', 'https://openlibrary.org/works/OL1581732W', 'https://covers.openlibrary.org/b/olid/OL1581732W-M.jpg', ARRAY['environment', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The fatal impact');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Environmental chemistry', 'Environmental chemistry — Stanley E. Manahan (1972). Chủ đề: Môi trường.

Nguồn chính thức: https://openlibrary.org/works/OL50482W · Kiểm chứng: 2026-12-10', 'ebook', 'Môi trường', 'Trung cấp', 'https://openlibrary.org/works/OL50482W', 'https://covers.openlibrary.org/b/olid/OL50482W-M.jpg', ARRAY['environment', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Environmental chemistry');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Modern construction handbook', 'Modern construction handbook — Andrew Watts, Klaus Bollinger, Brian Cody (2001). Chủ đề: Môi trường.

Nguồn chính thức: https://openlibrary.org/works/OL9056751W · Kiểm chứng: 2026-12-10', 'ebook', 'Môi trường', 'Trung cấp', 'https://openlibrary.org/works/OL9056751W', 'https://covers.openlibrary.org/b/olid/OL9056751W-M.jpg', ARRAY['environment', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Modern construction handbook');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Environmental economics', 'Environmental economics — Barry C. Field (1979). Chủ đề: Môi trường.

Nguồn chính thức: https://openlibrary.org/works/OL3245949W · Kiểm chứng: 2026-12-10', 'ebook', 'Môi trường', 'Trung cấp', 'https://openlibrary.org/works/OL3245949W', 'https://covers.openlibrary.org/b/olid/OL3245949W-M.jpg', ARRAY['environment', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Environmental economics');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Heredity and environment in the development of men', 'Heredity and environment in the development of men — Edwin Grant Conklin (1915). Chủ đề: Môi trường.

Nguồn chính thức: https://openlibrary.org/works/OL2573019W · Kiểm chứng: 2026-12-10', 'ebook', 'Môi trường', 'Trung cấp', 'https://openlibrary.org/works/OL2573019W', 'https://covers.openlibrary.org/b/olid/OL2573019W-M.jpg', ARRAY['environment', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Heredity and environment in the development of men');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'The ecological approach to visual perception', 'The ecological approach to visual perception — James Jerome Gibson (1979). Chủ đề: Môi trường.

Nguồn chính thức: https://openlibrary.org/works/OL5589051W · Kiểm chứng: 2026-12-10', 'ebook', 'Môi trường', 'Trung cấp', 'https://openlibrary.org/works/OL5589051W', 'https://covers.openlibrary.org/b/olid/OL5589051W-M.jpg', ARRAY['environment', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'The ecological approach to visual perception');
INSERT INTO learning_materials (title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)
SELECT 'Economics and the environment', 'Economics and the environment — Allen V. Kneese, Robert U. Ayres, Ralph C. d''Arge (1970). Chủ đề: Môi trường.

Nguồn chính thức: https://openlibrary.org/works/OL3747782W · Kiểm chứng: 2026-12-10', 'ebook', 'Môi trường', 'Trung cấp', 'https://openlibrary.org/works/OL3747782W', 'https://covers.openlibrary.org/b/olid/OL3747782W-M.jpg', ARRAY['environment', 'openlibrary', 'book']::text[], 'published', NOW(), NOW()
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Economics and the environment');

-- Tổng 196 sách.