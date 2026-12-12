-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- ============================================================================
-- EduMap — ALL MIGRATIONS (file gộp, idempotent)
-- ============================================================================
--
-- Gộp toàn bộ file trong backend/src/database/migrations/ thành MỘT file.
-- Mỗi phần giữ nguyên nội dung gốc.
--
-- THỨ TỰ: index -> schema -> fix dữ liệu -> seed.
-- ⚠️  `consolidate_user_roles` KHÔNG rollback được dữ liệu gốc. pg_dump trước.
--
-- Chạy: psql "$SUPABASE_URL" -f backend/src/database/migrations/all_migrations.sql
-- ============================================================================

-- --------------------------------------------------------------------------
-- INDEX — index còn thiếu
-- nguồn: add_missing_indexes.sql (622 dòng)
-- --------------------------------------------------------------------------

-- =====================================================
-- EduMap Missing Indexes Migration
-- =====================================================

-- This migration adds indexes for tables that are missing them
-- based on common query patterns and performance analysis

-- =====================================================
-- 1. EVENTS TABLE INDEXES
-- =====================================================

-- Index for filtering events by status
CREATE INDEX IF NOT EXISTS idx_events_status ON events(status);

-- Index for filtering events by type
CREATE INDEX IF NOT EXISTS idx_events_type ON events(type);

-- Index for filtering events by organizer
CREATE INDEX IF NOT EXISTS idx_events_organizer ON events(organizer_id);

-- Composite index for date range queries with status
CREATE INDEX IF NOT EXISTS idx_events_dates_status ON events(start_date, end_date, status);

-- =====================================================
-- 2. OPPORTUNITIES TABLE INDEXES
-- =====================================================

-- Index for filtering opportunities by deadline
CREATE INDEX IF NOT EXISTS idx_opportunities_deadline ON opportunities(deadline);

-- Index for filtering opportunities by status
CREATE INDEX IF NOT EXISTS idx_opportunities_status ON opportunities(status);

-- Index for filtering opportunities by type
CREATE INDEX IF NOT EXISTS idx_opportunities_type ON opportunities(type);

-- Composite index for active opportunities sorted by deadline
CREATE INDEX IF NOT EXISTS idx_opportunities_active_deadline ON opportunities(status, deadline);

-- =====================================================
-- 3. DONATION CAMPAIGNS TABLE INDEXES
-- =====================================================

-- Index for filtering campaigns by status
CREATE INDEX IF NOT EXISTS idx_donation_campaigns_status ON donation_campaigns(status);

-- Index for filtering campaigns by organizer
CREATE INDEX IF NOT EXISTS idx_donation_campaigns_organizer ON donation_campaigns(organizer_id);

-- Composite index for active campaigns sorted by end date
CREATE INDEX IF NOT EXISTS idx_donation_campaigns_active ON donation_campaigns(status, end_date);

-- =====================================================
-- 4. SURVEYS TABLE INDEXES
-- =====================================================

-- Index for filtering surveys by status
CREATE INDEX IF NOT EXISTS idx_surveys_status ON surveys(status);

-- Index for filtering surveys by creator
CREATE INDEX IF NOT EXISTS idx_surveys_created_by ON surveys(created_by);

-- Composite index for active surveys
CREATE INDEX IF NOT EXISTS idx_surveys_active_dates ON surveys(status, start_date, end_date);

-- =====================================================
-- 5. NOTIFICATIONS TABLE INDEXES
-- =====================================================

-- Composite index for user notifications with read status
CREATE INDEX IF NOT EXISTS idx_notifications_user_read ON notifications(user_id, is_read);

-- Index for filtering notifications by channel
CREATE INDEX IF NOT EXISTS idx_notifications_channel ON notifications(channel);

-- Composite index for unread notifications per user
CREATE INDEX IF NOT EXISTS idx_notifications_unread ON notifications(user_id, is_read, sent_at DESC);

-- =====================================================
-- 6. POSTS TABLE INDEXES
-- =====================================================

-- Index for filtering posts by status
CREATE INDEX IF NOT EXISTS idx_posts_status ON posts(status);

-- Index for filtering posts by group
CREATE INDEX IF NOT EXISTS idx_posts_group_created ON posts(group_id, created_at DESC);

-- Index for filtering posts by author
CREATE INDEX IF NOT EXISTS idx_posts_author_created ON posts(author_id, created_at DESC);

-- Composite index for pinned posts in a group
CREATE INDEX IF NOT EXISTS idx_posts_pinned ON posts(group_id, pinned, created_at DESC);

-- =====================================================
-- 7. COMMENTS TABLE INDEXES
-- =====================================================

-- Index for filtering comments by post
CREATE INDEX IF NOT EXISTS idx_comments_post_created ON comments(post_id, created_at);

-- Index for filtering comments by author
CREATE INDEX IF NOT EXISTS idx_comments_author ON comments(author_id);

-- Index for nested comments (parent_id)
CREATE INDEX IF NOT EXISTS idx_comments_parent ON comments(parent_id);

-- =====================================================
-- 8. GROUPS TABLE INDEXES
-- =====================================================

-- Index for filtering groups by type
CREATE INDEX IF NOT EXISTS idx_groups_type ON groups(type);

-- Index for filtering groups by privacy
CREATE INDEX IF NOT EXISTS idx_groups_privacy ON groups(privacy);

-- Index for filtering groups by owner
CREATE INDEX IF NOT EXISTS idx_groups_owner ON groups(owner_id);

-- =====================================================
-- 9. MENTORS TABLE INDEXES
-- =====================================================

-- Index for filtering mentors by verification status
CREATE INDEX IF NOT EXISTS idx_mentors_verified ON mentors(is_verified);

-- Index for filtering mentors by rating
CREATE INDEX IF NOT EXISTS idx_mentors_rating ON mentors(rating_avg DESC);

-- =====================================================
-- 10. BOOKINGS TABLE INDEXES
-- =====================================================

-- Index for filtering bookings by status
CREATE INDEX IF NOT EXISTS idx_bookings_status ON bookings(status);

-- Index for filtering bookings by student
CREATE INDEX IF NOT EXISTS idx_bookings_student ON bookings(student_id);

-- Index for filtering bookings by mentor
CREATE INDEX IF NOT EXISTS idx_bookings_mentor ON bookings(mentor_id);

-- Composite index for available slots (mentor + time range)
CREATE INDEX IF NOT EXISTS idx_bookings_mentor_time ON bookings(mentor_id, slot_start, slot_end);

-- =====================================================
-- 11. BADGES TABLE INDEXES
-- =====================================================

-- Index for filtering badges by category
CREATE INDEX IF NOT EXISTS idx_badges_category ON badges(category);

-- Index for filtering badges by rarity
CREATE INDEX IF NOT EXISTS idx_badges_rarity ON badges(rarity);

-- =====================================================
-- 12. USER_BADGES TABLE INDEXES
-- =====================================================

-- Composite index for user badges lookup
CREATE INDEX IF NOT EXISTS idx_user_badges_user_earned ON user_badges(user_id, earned_at DESC);

-- =====================================================
-- 13. USER_POINTS TABLE INDEXES
-- =====================================================

-- Index for filtering points by user
CREATE INDEX IF NOT EXISTS idx_user_points_user_created ON user_points(user_id, created_at DESC);

-- Index for filtering points by action
CREATE INDEX IF NOT EXISTS idx_user_points_action ON user_points(action);

-- Index for filtering points by source type
CREATE INDEX IF NOT EXISTS idx_user_points_source ON user_points(source_type, source_id);

-- =====================================================
-- 14. GREEN ACTIVITIES TABLE INDEXES
-- =====================================================

-- Index for filtering green activities by user
CREATE INDEX IF NOT EXISTS idx_green_activities_user ON green_activities(user_id);

-- Index for filtering green activities by challenge
CREATE INDEX IF NOT EXISTS idx_green_activities_challenge ON green_activities(challenge_id);

-- Index for filtering green activities by status
CREATE INDEX IF NOT EXISTS idx_green_activities_status ON green_activities(status);

-- =====================================================
-- 15. VOLUNTEER ACTIVITIES TABLE INDEXES
-- =====================================================

-- Index for filtering volunteer activities by user
CREATE INDEX IF NOT EXISTS idx_volunteer_activities_user ON volunteer_activities(volunteer_id);

-- Index for filtering volunteer activities by status
CREATE INDEX IF NOT EXISTS idx_volunteer_activities_status ON volunteer_activities(status);

-- Index for filtering volunteer activities by date
CREATE INDEX IF NOT EXISTS idx_volunteer_activities_date ON volunteer_activities(date);

-- =====================================================
-- 16. CERTIFICATES TABLE INDEXES
-- =====================================================

-- Index for filtering certificates by user
CREATE INDEX IF NOT EXISTS idx_certificates_user ON certificates(user_id);

-- Index for filtering certificates by type
CREATE INDEX IF NOT EXISTS idx_certificates_type ON certificates(type);

-- Index for certificate verification
CREATE INDEX IF NOT EXISTS idx_certificates_verify_code ON certificates(verify_code);

-- =====================================================
-- 17. WIFI LOCATIONS TABLE INDEXES
-- =====================================================

-- Index for filtering WiFi by verification status
CREATE INDEX IF NOT EXISTS idx_wifi_locations_verified ON wifi_locations(verified);

-- Index for filtering WiFi by rating
CREATE INDEX IF NOT EXISTS idx_wifi_locations_rating ON wifi_locations(rating_avg DESC);

-- Index for filtering WiFi by free/paid
CREATE INDEX IF NOT EXISTS idx_wifi_locations_free ON wifi_locations(is_free);

-- =====================================================
-- 18. STEM LABS TABLE INDEXES
-- =====================================================

-- Index for filtering STEM labs by booking availability
CREATE INDEX IF NOT EXISTS idx_stem_labs_booking ON stem_labs(booking_available);

-- =====================================================
-- 19. SHARED ITEMS TABLE INDEXES
-- =====================================================

-- Index for filtering shared items by status
CREATE INDEX IF NOT EXISTS idx_shared_items_status ON shared_items(status);

-- Index for filtering shared items by category
CREATE INDEX IF NOT EXISTS idx_shared_items_category ON shared_items(category);

-- Index for filtering shared items by owner
CREATE INDEX IF NOT EXISTS idx_shared_items_owner ON shared_items(owner_id);

-- =====================================================
-- 20. BORROW REQUESTS TABLE INDEXES
-- =====================================================

-- Index for filtering borrow requests by status
CREATE INDEX IF NOT EXISTS idx_borrow_requests_status ON borrow_requests(status);

-- Index for filtering borrow requests by item
CREATE INDEX IF NOT EXISTS idx_borrow_requests_item ON borrow_requests(item_id);

-- Index for filtering borrow requests by requester
CREATE INDEX IF NOT EXISTS idx_borrow_requests_requester ON borrow_requests(requester_id);

-- =====================================================
-- 21. SUPPORT TICKETS TABLE INDEXES
-- =====================================================

-- Index for filtering support tickets by status
CREATE INDEX IF NOT EXISTS idx_support_tickets_status ON support_tickets(status);

-- Index for filtering support tickets by priority
CREATE INDEX IF NOT EXISTS idx_support_tickets_priority ON support_tickets(priority);

-- Index for filtering support tickets by category
CREATE INDEX IF NOT EXISTS idx_support_tickets_category ON support_tickets(category);

-- Index for filtering support tickets by assignee
CREATE INDEX IF NOT EXISTS idx_support_tickets_assigned ON support_tickets(assigned_to);

-- =====================================================
-- 22. AUDIT LOGS TABLE INDEXES
-- =====================================================

-- Index for filtering audit logs by action
CREATE INDEX IF NOT EXISTS idx_audit_logs_action ON audit_logs(action);

-- Index for filtering audit logs by resource
CREATE INDEX IF NOT EXISTS idx_audit_logs_resource ON audit_logs(resource, resource_id);

-- Index for filtering audit logs by user
CREATE INDEX IF NOT EXISTS idx_audit_logs_user ON audit_logs(user_id);

-- Index for filtering audit logs by date
CREATE INDEX IF NOT EXISTS idx_audit_logs_created ON audit_logs(created_at DESC);

-- =====================================================
-- 23. EDUCATION STATS TABLE INDEXES
-- =====================================================

-- Composite index for education stats queries
CREATE INDEX IF NOT EXISTS idx_education_stats_region_year ON education_stats(region, year);

-- Index for filtering by metric type
CREATE INDEX IF NOT EXISTS idx_education_stats_metric ON education_stats(metric_type);

-- =====================================================
-- 24. USER LEARNING HISTORY TABLE INDEXES
-- =====================================================

-- Index for filtering learning history by user
CREATE INDEX IF NOT EXISTS idx_user_learning_history_user ON user_learning_history(user_id);

-- Index for filtering learning history by material
CREATE INDEX IF NOT EXISTS idx_user_learning_history_material ON user_learning_history(material_id);

-- Index for filtering learning history by action
CREATE INDEX IF NOT EXISTS idx_user_learning_history_action ON user_learning_history(action);

-- Composite index for user progress tracking
CREATE INDEX IF NOT EXISTS idx_user_learning_history_user_action ON user_learning_history(user_id, action, created_at DESC);

-- =====================================================
-- 25. CAREER PATHS TABLE INDEXES
-- =====================================================

-- Index for filtering career paths by demand level
CREATE INDEX IF NOT EXISTS idx_career_paths_demand ON career_paths(demand_level);

-- =====================================================
-- 26. SCHOLARSHIPS TABLE INDEXES (additional)
-- =====================================================

-- Index for filtering scholarships by provider
CREATE INDEX IF NOT EXISTS idx_scholarships_provider ON scholarships(provider);

-- =====================================================
-- 27. JOBS TABLE INDEXES (additional)
-- =====================================================

-- Index for filtering jobs by company
CREATE INDEX IF NOT EXISTS idx_jobs_company ON jobs(company_name);

-- Index for filtering jobs by location
CREATE INDEX IF NOT EXISTS idx_jobs_location ON jobs(location);

-- Index for filtering jobs by experience level
CREATE INDEX IF NOT EXISTS idx_jobs_experience ON jobs(experience_level);

-- Composite index for active jobs sorted by deadline
CREATE INDEX IF NOT EXISTS idx_jobs_active_deadline ON jobs(status, application_deadline);

-- =====================================================
-- 28. APPLICATIONS TABLE INDEXES (additional)
-- =====================================================

-- Composite index for job applications by status
CREATE INDEX IF NOT EXISTS idx_applications_status ON applications(status, created_at DESC);

-- =====================================================
-- 29. BUSINESS PROFILES TABLE INDEXES
-- =====================================================

-- Index for filtering business profiles by industry
CREATE INDEX IF NOT EXISTS idx_business_profiles_industry ON business_profiles(industry);

-- Index for filtering business profiles by verification
CREATE INDEX IF NOT EXISTS idx_business_profiles_verified ON business_profiles(is_verified);

-- =====================================================
-- 30. PRODUCTS TABLE INDEXES
-- =====================================================

-- Index for filtering products by category
CREATE INDEX IF NOT EXISTS idx_products_category ON products(category);

-- Index for filtering products by price
CREATE INDEX IF NOT EXISTS idx_products_price ON products(price);

-- Index for filtering products by business
CREATE INDEX IF NOT EXISTS idx_products_business ON products(business_profile_id);

-- =====================================================
-- 31. BUSINESS SERVICES TABLE INDEXES
-- =====================================================

-- Index for filtering services by category
CREATE INDEX IF NOT EXISTS idx_business_services_category ON business_services(category);

-- Index for filtering services by business
CREATE INDEX IF NOT EXISTS idx_business_services_business ON business_services(business_profile_id);

-- =====================================================
-- 32. CHAT MESSAGES TABLE INDEXES
-- =====================================================

-- Index for filtering chat messages by sender
CREATE INDEX IF NOT EXISTS idx_chat_messages_sender ON chat_messages(sender_id);

-- Index for filtering chat messages by receiver
CREATE INDEX IF NOT EXISTS idx_chat_messages_receiver ON chat_messages(receiver_id);

-- Index for filtering chat messages by group
CREATE INDEX IF NOT EXISTS idx_chat_messages_group ON chat_messages(group_id);

-- Composite index for conversation messages
CREATE INDEX IF NOT EXISTS idx_chat_messages_conversation ON chat_messages(sender_id, receiver_id, created_at DESC);

-- =====================================================
-- 33. AI CONVERSATIONS TABLE INDEXES
-- =====================================================

-- Index for filtering conversations by user
CREATE INDEX IF NOT EXISTS idx_ai_conversations_user ON ai_conversations(user_id);

-- Index for filtering conversations by model
CREATE INDEX IF NOT EXISTS idx_ai_conversations_model ON ai_conversations(model);

-- =====================================================
-- 34. AI MESSAGES TABLE INDEXES
-- =====================================================

-- Index for filtering messages by conversation
CREATE INDEX IF NOT EXISTS idx_ai_messages_conversation ON ai_messages(conversation_id, created_at);

-- Index for filtering messages by role
CREATE INDEX IF NOT EXISTS idx_ai_messages_role ON ai_messages(role);

-- =====================================================
-- 35. INTERNSHIPS TABLE INDEXES (additional)
-- =====================================================

-- Index for filtering internships by field
CREATE INDEX IF NOT EXISTS idx_internships_field ON internships(field);

-- Index for filtering internships by status
CREATE INDEX IF NOT EXISTS idx_internships_status ON internships(status);

-- Index for filtering internships by deadline
CREATE INDEX IF NOT EXISTS idx_internships_deadline ON internships(deadline);

-- =====================================================
-- 36. LEARNING MATERIALS TABLE INDEXES (additional)
-- =====================================================

-- Index for filtering materials by status
CREATE INDEX IF NOT EXISTS idx_learning_materials_status ON learning_materials(status);

-- Index for filtering materials by author
CREATE INDEX IF NOT EXISTS idx_learning_materials_author ON learning_materials(author_id);

-- Index for filtering materials by type
CREATE INDEX IF NOT EXISTS idx_learning_materials_type ON learning_materials(type);

-- Index for filtering materials by subject
CREATE INDEX IF NOT EXISTS idx_learning_materials_subject ON learning_materials(subject);

-- Index for filtering materials by grade
CREATE INDEX IF NOT EXISTS idx_learning_materials_grade ON learning_materials(grade);

-- =====================================================
-- 37. MAP REVIEWS TABLE INDEXES
-- =====================================================

-- Index for filtering reviews by point
CREATE INDEX IF NOT EXISTS idx_map_reviews_point ON map_reviews(point_id);

-- Index for filtering reviews by user
CREATE INDEX IF NOT EXISTS idx_map_reviews_user ON map_reviews(user_id);

-- Index for filtering reviews by rating
CREATE INDEX IF NOT EXISTS idx_map_reviews_rating ON map_reviews(rating);

-- =====================================================
-- 38. MATERIAL RATINGS TABLE INDEXES
-- =====================================================

-- Index for filtering ratings by material
CREATE INDEX IF NOT EXISTS idx_material_ratings_material ON material_ratings(material_id);

-- Index for filtering ratings by user
CREATE INDEX IF NOT EXISTS idx_material_ratings_user ON material_ratings(user_id);

-- Index for filtering ratings by rating value
CREATE INDEX IF NOT EXISTS idx_material_ratings_rating ON material_ratings(rating);

-- =====================================================
-- 39. EVENT REGISTRATIONS TABLE INDEXES
-- =====================================================

-- Index for filtering registrations by event
CREATE INDEX IF NOT EXISTS idx_event_registrations_event ON event_registrations(event_id);

-- Index for filtering registrations by user
CREATE INDEX IF NOT EXISTS idx_event_registrations_user ON event_registrations(user_id);

-- Index for filtering registrations by status
CREATE INDEX IF NOT EXISTS idx_event_registrations_status ON event_registrations(status);

-- =====================================================
-- 40. DONATIONS TABLE INDEXES
-- =====================================================

-- Index for filtering donations by donor
CREATE INDEX IF NOT EXISTS idx_donations_donor ON donations(donor_id);

-- Index for filtering donations by campaign
CREATE INDEX IF NOT EXISTS idx_donations_campaign ON donations(campaign_id);

-- Index for filtering donations by status
CREATE INDEX IF NOT EXISTS idx_donations_status ON donations(payment_status);

-- Index for filtering donations by date
CREATE INDEX IF NOT EXISTS idx_donations_created ON donations(created_at DESC);

-- =====================================================
-- 41. SURVEY RESPONSES TABLE INDEXES
-- =====================================================

-- Index for filtering responses by survey
CREATE INDEX IF NOT EXISTS idx_survey_responses_survey ON survey_responses(survey_id);

-- Index for filtering responses by user
CREATE INDEX IF NOT EXISTS idx_survey_responses_user ON survey_responses(user_id);

-- =====================================================
-- 42. GREEN CHALLENGES TABLE INDEXES
-- =====================================================

-- Index for filtering challenges by status
CREATE INDEX IF NOT EXISTS idx_green_challenges_status ON green_challenges(status);

-- Index for filtering challenges by type
CREATE INDEX IF NOT EXISTS idx_green_challenges_type ON green_challenges(type);

-- Index for filtering challenges by creator
CREATE INDEX IF NOT EXISTS idx_green_challenges_creator ON green_challenges(created_by);

-- =====================================================
-- 43. MAP CATEGORIES TABLE INDEXES
-- =====================================================

-- Index for filtering categories by parent
CREATE INDEX IF NOT EXISTS idx_map_categories_parent ON map_categories(parent_id);

-- Index for filtering categories by active status
CREATE INDEX IF NOT EXISTS idx_map_categories_active ON map_categories(is_active);

-- Index for ordering categories
CREATE INDEX IF NOT EXISTS idx_map_categories_order ON map_categories(display_order);

-- =====================================================
-- 44. LOCATION CATEGORIES TABLE INDEXES
-- =====================================================

-- Index for filtering location categories by name
CREATE INDEX IF NOT EXISTS idx_location_categories_name ON location_categories(name);

-- =====================================================
-- 45. LOCATIONS TABLE INDEXES (additional)
-- =====================================================

-- Index for filtering locations by created_by
CREATE INDEX IF NOT EXISTS idx_locations_created_by ON locations(created_by);

-- Index for filtering locations by rating
CREATE INDEX IF NOT EXISTS idx_locations_rating ON locations(rating_avg DESC);

-- =====================================================
-- 46. ROLE PERMISSIONS TABLE INDEXES
-- =====================================================

-- Composite index for role permissions lookup
CREATE INDEX IF NOT EXISTS idx_role_permissions_role ON role_permissions(role_id);

-- Index for filtering by permission
CREATE INDEX IF NOT EXISTS idx_role_permissions_permission ON role_permissions(permission_id);

-- =====================================================
-- 47. MODULES TABLE INDEXES
-- =====================================================

-- Index for filtering modules by name
CREATE INDEX IF NOT EXISTS idx_modules_name ON modules(name);

-- =====================================================
-- 48. FEATURES TABLE INDEXES
-- =====================================================

-- Index for filtering features by module
CREATE INDEX IF NOT EXISTS idx_features_module ON features(module_id);

-- Index for filtering features by name
CREATE INDEX IF NOT EXISTS idx_features_name ON features(name);

-- =====================================================
-- 49. PERMISSIONS TABLE INDEXES
-- =====================================================

-- Index for filtering permissions by resource
CREATE INDEX IF NOT EXISTS idx_permissions_resource ON permissions(resource);

-- Index for filtering permissions by action
CREATE INDEX IF NOT EXISTS idx_permissions_action ON permissions(action);

-- =====================================================
-- 50. ROLES TABLE INDEXES
-- =====================================================

-- Index for filtering roles by level
CREATE INDEX IF NOT EXISTS idx_roles_level ON roles(level);

-- Index for filtering roles by system created
CREATE INDEX IF NOT EXISTS idx_roles_system ON roles(system_created);

-- =====================================================
-- SUMMARY
-- =====================================================
-- This migration adds 100+ indexes across all tables
-- covering common query patterns for:
-- - Filtering by status, type, category
-- - Sorting by date, rating, popularity
-- - Joining related tables
-- - Composite queries for dashboard analytics
-- =====================================================


-- --------------------------------------------------------------------------
-- SCHEMA — enum types module nghề nghiệp (drift production thiếu 5 type)
-- nguồn: fix_career_enums.sql
-- --------------------------------------------------------------------------
DO $$ BEGIN
    CREATE TYPE job_type_enum AS ENUM ('full_time', 'part_time', 'internship', 'freelance', 'contract', 'course');
EXCEPTION WHEN duplicate_object THEN RAISE NOTICE 'job_type_enum: da ton tai, bo qua';
WHEN others THEN RAISE WARNING 'job_type_enum: %', SQLERRM; END $$;

DO $$ BEGIN
    CREATE TYPE job_status_enum AS ENUM ('active', 'inactive', 'closed', 'pending');
EXCEPTION WHEN duplicate_object THEN RAISE NOTICE 'job_status_enum: da ton tai, bo qua';
WHEN others THEN RAISE WARNING 'job_status_enum: %', SQLERRM; END $$;

DO $$ BEGIN
    CREATE TYPE user_career_status_enum AS ENUM ('active', 'inactive', 'completed');
EXCEPTION WHEN duplicate_object THEN RAISE NOTICE 'user_career_status_enum: da ton tai, bo qua';
WHEN others THEN RAISE WARNING 'user_career_status_enum: %', SQLERRM; END $$;

DO $$ BEGIN
    CREATE TYPE skill_proficiency_enum AS ENUM ('beginner', 'intermediate', 'advanced', 'expert');
EXCEPTION WHEN duplicate_object THEN RAISE NOTICE 'skill_proficiency_enum: da ton tai, bo qua';
WHEN others THEN RAISE WARNING 'skill_proficiency_enum: %', SQLERRM; END $$;

DO $$ BEGIN
    CREATE TYPE application_status_enum AS ENUM ('pending', 'reviewed', 'accepted', 'rejected', 'withdrawn');
EXCEPTION WHEN duplicate_object THEN RAISE NOTICE 'application_status_enum: da ton tai, bo qua';
WHEN others THEN RAISE WARNING 'application_status_enum: %', SQLERRM; END $$;

DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema = 'public' AND table_name = 'jobs'
                 AND column_name = 'job_type' AND data_type = 'USER-DEFINED'
                 AND udt_name <> 'job_type_enum') THEN
        ALTER TABLE jobs ALTER COLUMN job_type DROP DEFAULT;
        ALTER TABLE jobs ALTER COLUMN job_type TYPE job_type_enum
            USING (CASE WHEN job_type::text IN ('full_time', 'part_time', 'internship', 'freelance', 'contract', 'course')
                        THEN job_type::text::job_type_enum ELSE 'full_time'::job_type_enum END);
        ALTER TABLE jobs ALTER COLUMN job_type SET DEFAULT 'full_time';
        RAISE NOTICE 'jobs.job_type -> job_type_enum';
    END IF;
EXCEPTION WHEN others THEN RAISE WARNING 'jobs.job_type: %', SQLERRM; END $$;

DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema = 'public' AND table_name = 'jobs'
                 AND column_name = 'status' AND data_type = 'USER-DEFINED'
                 AND udt_name <> 'job_status_enum') THEN
        ALTER TABLE jobs ALTER COLUMN status DROP DEFAULT;
        ALTER TABLE jobs ALTER COLUMN status TYPE job_status_enum
            USING (CASE WHEN status::text IN ('active', 'inactive', 'closed', 'pending')
                        THEN status::text::job_status_enum ELSE 'active'::job_status_enum END);
        ALTER TABLE jobs ALTER COLUMN status SET DEFAULT 'active';
        RAISE NOTICE 'jobs.status -> job_status_enum';
    END IF;
EXCEPTION WHEN others THEN RAISE WARNING 'jobs.status: %', SQLERRM; END $$;

DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema = 'public' AND table_name = 'user_careers'
                 AND column_name = 'status' AND data_type = 'USER-DEFINED'
                 AND udt_name <> 'user_career_status_enum') THEN
        ALTER TABLE user_careers ALTER COLUMN status DROP DEFAULT;
        ALTER TABLE user_careers ALTER COLUMN status TYPE user_career_status_enum
            USING (CASE WHEN status::text IN ('active', 'inactive', 'completed')
                        THEN status::text::user_career_status_enum ELSE 'active'::user_career_status_enum END);
        ALTER TABLE user_careers ALTER COLUMN status SET DEFAULT 'active';
        RAISE NOTICE 'user_careers.status -> user_career_status_enum';
    END IF;
EXCEPTION WHEN others THEN RAISE WARNING 'user_careers.status: %', SQLERRM; END $$;

DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema = 'public' AND table_name = 'user_skills'
                 AND column_name = 'proficiency_level' AND data_type = 'USER-DEFINED'
                 AND udt_name <> 'skill_proficiency_enum') THEN
        ALTER TABLE user_skills ALTER COLUMN proficiency_level DROP DEFAULT;
        ALTER TABLE user_skills ALTER COLUMN proficiency_level TYPE skill_proficiency_enum
            USING (CASE WHEN proficiency_level::text IN ('beginner', 'intermediate', 'advanced', 'expert')
                        THEN proficiency_level::text::skill_proficiency_enum ELSE 'beginner'::skill_proficiency_enum END);
        ALTER TABLE user_skills ALTER COLUMN proficiency_level SET DEFAULT 'beginner';
        RAISE NOTICE 'user_skills.proficiency_level -> skill_proficiency_enum';
    END IF;
EXCEPTION WHEN others THEN RAISE WARNING 'user_skills.proficiency_level: %', SQLERRM; END $$;

DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema = 'public' AND table_name = 'applications'
                 AND column_name = 'status' AND data_type = 'USER-DEFINED'
                 AND udt_name <> 'application_status_enum') THEN
        ALTER TABLE applications ALTER COLUMN status DROP DEFAULT;
        ALTER TABLE applications ALTER COLUMN status TYPE application_status_enum
            USING (CASE WHEN status::text IN ('pending', 'reviewed', 'accepted', 'rejected', 'withdrawn')
                        THEN status::text::application_status_enum ELSE 'pending'::application_status_enum END);
        ALTER TABLE applications ALTER COLUMN status SET DEFAULT 'pending';
        RAISE NOTICE 'applications.status -> application_status_enum';
    END IF;
EXCEPTION WHEN others THEN RAISE WARNING 'applications.status: %', SQLERRM; END $$;


-- --------------------------------------------------------------------------
-- SCHEMA — sửa cột/bảng lệch
-- nguồn: schema_fixes.sql (630 dòng)
-- --------------------------------------------------------------------------

-- =====================================================
-- EduMap Schema Fixes and Improvements
-- =====================================================
-- This migration fixes issues found in the original schema
-- and adds missing constraints and validations

-- =====================================================
-- 1. ADD MISSING CHECK CONSTRAINTS
-- =====================================================

-- Users table constraints
DO $$ BEGIN
ALTER TABLE users ADD CONSTRAINT chk_users_email_format 
    CHECK (email ~* '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$');
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_users_email_format: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_users_email_format: %', SQLERRM;
END $$;


-- Thêm cột date_of_birth và major nếu chưa tồn tại
ALTER TABLE users ADD COLUMN IF NOT EXISTS date_of_birth DATE;
ALTER TABLE users ADD COLUMN IF NOT EXISTS major VARCHAR(255);

DO $$ BEGIN
ALTER TABLE users ADD CONSTRAINT chk_users_status
    CHECK (status IN ('active', 'inactive', 'suspended', 'deleted'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_users_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_users_status: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE users ADD CONSTRAINT chk_users_provider 
    CHECK (provider IN ('local', 'google', 'github', 'facebook', 'twitter'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_users_provider: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_users_provider: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE users ADD CONSTRAINT chk_users_level 
    CHECK (level >= 1 AND level <= 100);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_users_level: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_users_level: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE users ADD CONSTRAINT chk_users_points 
    CHECK (points >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_users_points: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_users_points: %', SQLERRM;
END $$;


-- Roles table constraints
DO $$ BEGIN
ALTER TABLE roles ADD CONSTRAINT chk_roles_level 
    CHECK (level >= 0 AND level <= 100);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_roles_level: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_roles_level: %', SQLERRM;
END $$;


-- Permissions table constraints
DO $$ BEGIN
ALTER TABLE permissions ADD CONSTRAINT chk_permissions_action 
    CHECK (action IN ('create', 'read', 'update', 'delete', 'manage', 'admin'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_permissions_action: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_permissions_action: %', SQLERRM;
END $$;


-- Map Points constraints
DO $$ BEGIN
ALTER TABLE map_points ADD CONSTRAINT chk_map_points_status 
    CHECK (status IN ('pending', 'approved', 'rejected', 'archived'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_map_points_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_map_points_status: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE map_points ADD CONSTRAINT chk_map_points_rating 
    CHECK (rating_avg >= 0 AND rating_avg <= 5);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_map_points_rating: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_map_points_rating: %', SQLERRM;
END $$;


-- Map Reviews constraints
DO $$ BEGIN
ALTER TABLE map_reviews ADD CONSTRAINT chk_map_reviews_rating 
    CHECK (rating >= 1 AND rating <= 5);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_map_reviews_rating: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_map_reviews_rating: %', SQLERRM;
END $$;


-- Learning Materials constraints
DO $$ BEGIN
ALTER TABLE learning_materials ADD CONSTRAINT chk_learning_materials_type 
    CHECK (type IN ('video', 'pdf', 'course', 'ebook', 'article', 'tutorial', 'podcast'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_learning_materials_type: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_learning_materials_type: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE learning_materials ADD CONSTRAINT chk_learning_materials_status 
    CHECK (status IN ('draft', 'review', 'published', 'archived'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_learning_materials_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_learning_materials_status: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE learning_materials ADD CONSTRAINT chk_learning_materials_rating 
    CHECK (rating_avg >= 0 AND rating_avg <= 5);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_learning_materials_rating: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_learning_materials_rating: %', SQLERRM;
END $$;


-- Material Ratings constraints
DO $$ BEGIN
ALTER TABLE material_ratings ADD CONSTRAINT chk_material_ratings_rating 
    CHECK (rating >= 1 AND rating <= 5);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_material_ratings_rating: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_material_ratings_rating: %', SQLERRM;
END $$;


-- Events constraints
DO $$ BEGIN
ALTER TABLE events ADD CONSTRAINT chk_events_type 
    CHECK (type IN ('workshop', 'hackathon', 'seminar', 'camp', 'conference', 'meetup', 'webinar'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_events_type: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_events_type: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE events ADD CONSTRAINT chk_events_status 
    CHECK (status IN ('upcoming', 'ongoing', 'completed', 'cancelled', 'postponed'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_events_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_events_status: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE events ADD CONSTRAINT chk_events_dates 
    CHECK (end_date > start_date);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_events_dates: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_events_dates: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE events ADD CONSTRAINT chk_events_capacity 
    CHECK (capacity >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_events_capacity: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_events_capacity: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE events ADD CONSTRAINT chk_events_registered_count 
    CHECK (registered_count >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_events_registered_count: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_events_registered_count: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE events ADD CONSTRAINT chk_events_price 
    CHECK (price >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_events_price: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_events_price: %', SQLERRM;
END $$;


-- =====================================================
-- 2. ADD MISSING PROFILE FIELDS
-- =====================================================

-- user_preferences: thêm cột lưu cài đặt thông báo chi tiết
ALTER TABLE user_preferences ADD COLUMN IF NOT EXISTS notification_settings TEXT;

-- Event Registrations constraints
DO $$ BEGIN
ALTER TABLE event_registrations ADD CONSTRAINT chk_event_registrations_status 
    CHECK (status IN ('registered', 'attended', 'cancelled', 'waitlisted'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_event_registrations_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_event_registrations_status: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE event_registrations ADD CONSTRAINT chk_event_registrations_feedback_rating 
    CHECK (feedback_rating IS NULL OR (feedback_rating >= 1 AND feedback_rating <= 5));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_event_registrations_feedback_rating: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_event_registrations_feedback_rating: %', SQLERRM;
END $$;


-- Opportunities constraints
DO $$ BEGIN
ALTER TABLE opportunities ADD CONSTRAINT chk_opportunities_type 
    CHECK (type IN ('scholarship', 'internship', 'hackathon', 'research', 'volunteer', 'job', 'other'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_opportunities_type: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_opportunities_type: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE opportunities ADD CONSTRAINT chk_opportunities_status 
    CHECK (status IN ('open', 'closed', 'expired', 'draft'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_opportunities_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_opportunities_status: %', SQLERRM;
END $$;


-- AI Conversations constraints
DO $$ BEGIN
ALTER TABLE ai_conversations ADD CONSTRAINT chk_ai_conversations_model 
    CHECK (model IN ('@cf/meta/llama-3.1-8b-instruct-fp8', '@cf/meta/llama-3.3-70b-instruct-fp8-fast', '@cf/google/gemma-7b-it-lora', '@cf/mistralai/mistral-small-3.1-24b-instruct', 'gpt-4', 'gpt-3.5', 'claude', 'other'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_ai_conversations_model: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_ai_conversations_model: %', SQLERRM;
END $$;


-- AI Messages constraints
DO $$ BEGIN
ALTER TABLE ai_messages ADD CONSTRAINT chk_ai_messages_role 
    CHECK (role IN ('user', 'assistant', 'system'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_ai_messages_role: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_ai_messages_role: %', SQLERRM;
END $$;


-- Badges constraints
DO $$ BEGIN
ALTER TABLE badges ADD CONSTRAINT chk_badges_category 
    CHECK (category IN ('onboarding', 'engagement', 'community', 'learning', 'career', 'scholarship', 'events', 'green', 'volunteer', 'hackathon', 'donation', 'share', 'certificate', 'survey', 'ai', 'special', 'milestone', 'mentorship', 'international', 'innovation'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_badges_category: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_badges_category: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE badges ADD CONSTRAINT chk_badges_rarity 
    CHECK (rarity IN ('common', 'rare', 'epic', 'legendary'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_badges_rarity: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_badges_rarity: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE badges ADD CONSTRAINT chk_badges_points_criteria 
    CHECK (points_criteria > 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_badges_points_criteria: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_badges_points_criteria: %', SQLERRM;
END $$;


-- Groups constraints
DO $$ BEGIN
ALTER TABLE groups ADD CONSTRAINT chk_groups_type 
    CHECK (type IN ('study', 'club', 'project', 'social', 'professional'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_groups_type: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_groups_type: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE groups ADD CONSTRAINT chk_groups_privacy 
    CHECK (privacy IN ('public', 'private', 'secret'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_groups_privacy: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_groups_privacy: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE groups ADD CONSTRAINT chk_groups_member_count 
    CHECK (member_count >= 1);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_groups_member_count: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_groups_member_count: %', SQLERRM;
END $$;


-- Posts constraints
DO $$ BEGIN
ALTER TABLE posts ADD CONSTRAINT chk_posts_status 
    CHECK (status IN ('active', 'hidden', 'deleted', 'pending', 'rejected'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_posts_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_posts_status: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE posts ADD CONSTRAINT chk_posts_like_count 
    CHECK (like_count >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_posts_like_count: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_posts_like_count: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE posts ADD CONSTRAINT chk_posts_comment_count 
    CHECK (comment_count >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_posts_comment_count: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_posts_comment_count: %', SQLERRM;
END $$;


-- Comments constraints
DO $$ BEGIN
ALTER TABLE comments ADD CONSTRAINT chk_comments_like_count 
    CHECK (like_count >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_comments_like_count: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_comments_like_count: %', SQLERRM;
END $$;


-- Mentors constraints
DO $$ BEGIN
ALTER TABLE mentors ADD CONSTRAINT chk_mentors_experience_years 
    CHECK (experience_years >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_mentors_experience_years: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_mentors_experience_years: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE mentors ADD CONSTRAINT chk_mentors_rating_avg 
    CHECK (rating_avg >= 0 AND rating_avg <= 5);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_mentors_rating_avg: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_mentors_rating_avg: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE mentors ADD CONSTRAINT chk_mentors_total_sessions 
    CHECK (total_sessions >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_mentors_total_sessions: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_mentors_total_sessions: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE mentors ADD CONSTRAINT chk_mentors_hourly_rate 
    CHECK (hourly_rate >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_mentors_hourly_rate: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_mentors_hourly_rate: %', SQLERRM;
END $$;


-- Bookings constraints
DO $$ BEGIN
ALTER TABLE bookings ADD CONSTRAINT chk_bookings_status 
    CHECK (status IN ('pending', 'confirmed', 'completed', 'cancelled', 'no_show'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_bookings_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_bookings_status: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE bookings ADD CONSTRAINT chk_bookings_dates 
    CHECK (slot_end > slot_start);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_bookings_dates: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_bookings_dates: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE bookings ADD CONSTRAINT chk_bookings_rating 
    CHECK (rating IS NULL OR (rating >= 1 AND rating <= 5));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_bookings_rating: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_bookings_rating: %', SQLERRM;
END $$;


-- Donation Campaigns constraints
DO $$ BEGIN
ALTER TABLE donation_campaigns ADD CONSTRAINT chk_donation_campaigns_status 
    CHECK (status IN ('active', 'completed', 'cancelled', 'draft'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_donation_campaigns_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_donation_campaigns_status: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE donation_campaigns ADD CONSTRAINT chk_donation_campaigns_amounts 
    CHECK (target_amount > 0 AND current_amount >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_donation_campaigns_amounts: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_donation_campaigns_amounts: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE donation_campaigns ADD CONSTRAINT chk_donation_campaigns_current_leq_target 
    CHECK (current_amount <= target_amount);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_donation_campaigns_current_leq_target: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_donation_campaigns_current_leq_target: %', SQLERRM;
END $$;


-- Donations constraints
DO $$ BEGIN
ALTER TABLE donations ADD CONSTRAINT chk_donations_amount 
    CHECK (amount > 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_donations_amount: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_donations_amount: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE donations ADD CONSTRAINT chk_donations_currency 
    CHECK (currency IN ('VND', 'USD', 'EUR', 'GBP', 'JPY'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_donations_currency: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_donations_currency: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE donations ADD CONSTRAINT chk_donations_payment_method 
    CHECK (payment_method IN ('bank_transfer', 'credit_card', 'e_wallet', 'cash', 'other'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_donations_payment_method: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_donations_payment_method: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE donations ADD CONSTRAINT chk_donations_payment_status 
    CHECK (payment_status IN ('pending', 'confirmed', 'completed', 'failed', 'refunded'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_donations_payment_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_donations_payment_status: %', SQLERRM;
END $$;


-- Volunteer Activities constraints
DO $$ BEGIN
ALTER TABLE volunteer_activities ADD CONSTRAINT chk_volunteer_activities_hours 
    CHECK (hours > 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_volunteer_activities_hours: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_volunteer_activities_hours: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE volunteer_activities ADD CONSTRAINT chk_volunteer_activities_status 
    CHECK (status IN ('pending', 'verified', 'rejected'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_volunteer_activities_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_volunteer_activities_status: %', SQLERRM;
END $$;


-- Certificates constraints
DO $$ BEGIN
ALTER TABLE certificates ADD CONSTRAINT chk_certificates_type 
    CHECK (type IN ('workshop', 'volunteer', 'course', 'achievement', 'completion', 'recognition'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_certificates_type: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_certificates_type: %', SQLERRM;
END $$;


-- Surveys constraints
DO $$ BEGIN
ALTER TABLE surveys ADD CONSTRAINT chk_surveys_status 
    CHECK (status IN ('active', 'inactive', 'draft', 'closed'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_surveys_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_surveys_status: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE surveys ADD CONSTRAINT chk_surveys_response_count 
    CHECK (response_count >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_surveys_response_count: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_surveys_response_count: %', SQLERRM;
END $$;


-- Survey Responses constraints
DO $$ BEGIN
ALTER TABLE survey_responses ADD CONSTRAINT chk_survey_responses_answers 
    CHECK (jsonb_typeof(answers_json) = 'object');
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_survey_responses_answers: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_survey_responses_answers: %', SQLERRM;
END $$;


-- Notifications constraints
DO $$ BEGIN
ALTER TABLE notifications ADD CONSTRAINT chk_notifications_channel 
    CHECK (channel IN ('push', 'email', 'in_app', 'sms'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_notifications_channel: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_notifications_channel: %', SQLERRM;
END $$;


-- Green Challenges constraints
DO $$ BEGIN
ALTER TABLE green_challenges ADD CONSTRAINT chk_green_challenges_type 
    CHECK (type IN ('recycle', 'plant', 'save', 'educate', 'community', 'other'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_green_challenges_type: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_green_challenges_type: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE green_challenges ADD CONSTRAINT chk_green_challenges_status 
    CHECK (status IN ('active', 'completed', 'cancelled', 'draft'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_green_challenges_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_green_challenges_status: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE green_challenges ADD CONSTRAINT chk_green_challenges_points_reward 
    CHECK (points_reward > 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_green_challenges_points_reward: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_green_challenges_points_reward: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE green_challenges ADD CONSTRAINT chk_green_challenges_participant_count 
    CHECK (participant_count >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_green_challenges_participant_count: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_green_challenges_participant_count: %', SQLERRM;
END $$;


-- Green Activities constraints
DO $$ BEGIN
ALTER TABLE green_activities ADD CONSTRAINT chk_green_activities_status 
    CHECK (status IN ('pending', 'verified', 'rejected'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_green_activities_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_green_activities_status: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE green_activities ADD CONSTRAINT chk_green_activities_carbon_saved 
    CHECK (carbon_saved_kg >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_green_activities_carbon_saved: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_green_activities_carbon_saved: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE green_activities ADD CONSTRAINT chk_green_activities_points_earned 
    CHECK (points_earned >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_green_activities_points_earned: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_green_activities_points_earned: %', SQLERRM;
END $$;


-- Career Paths constraints
DO $$ BEGIN
ALTER TABLE career_paths ADD CONSTRAINT chk_career_paths_demand_level 
    CHECK (demand_level IN ('low', 'medium', 'high', 'very_high'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_career_paths_demand_level: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_career_paths_demand_level: %', SQLERRM;
END $$;


-- WiFi Locations constraints
DO $$ BEGIN
ALTER TABLE wifi_locations ADD CONSTRAINT chk_wifi_locations_speed 
    CHECK (speed_mbps >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_wifi_locations_speed: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_wifi_locations_speed: %', SQLERRM;
END $$;


-- STEM Labs constraints
DO $$ BEGIN
ALTER TABLE stem_labs ADD CONSTRAINT chk_stem_labs_capacity 
    CHECK (capacity > 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_stem_labs_capacity: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_stem_labs_capacity: %', SQLERRM;
END $$;


-- Chat Messages constraints
DO $$ BEGIN
ALTER TABLE chat_messages ADD CONSTRAINT chk_chat_messages_type 
    CHECK (type IN ('text', 'image', 'file', 'audio', 'video', 'system'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_chat_messages_type: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_chat_messages_type: %', SQLERRM;
END $$;


-- Audit Logs constraints
DO $$ BEGIN
ALTER TABLE audit_logs ADD CONSTRAINT chk_audit_logs_action 
    CHECK (action IN ('create', 'read', 'update', 'delete', 'login', 'logout', 'export', 'import', 'other'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_audit_logs_action: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_audit_logs_action: %', SQLERRM;
END $$;


-- Education Stats constraints
DO $$ BEGIN
ALTER TABLE education_stats ADD CONSTRAINT chk_education_stats_metric_type 
    CHECK (metric_type IN ('literacy_rate', 'enrollment', 'graduation', 'dropout', 'student_teacher_ratio', 'infrastructure', 'spending', 'other'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_education_stats_metric_type: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_education_stats_metric_type: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE education_stats ADD CONSTRAINT chk_education_stats_metric_value 
    CHECK (metric_value >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_education_stats_metric_value: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_education_stats_metric_value: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE education_stats ADD CONSTRAINT chk_education_stats_year 
    CHECK (year >= 1900 AND year <= 2100);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_education_stats_year: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_education_stats_year: %', SQLERRM;
END $$;


-- User Learning History constraints
DO $$ BEGIN
ALTER TABLE user_learning_history ADD CONSTRAINT chk_user_learning_history_action 
    CHECK (action IN ('view', 'download', 'complete', 'bookmark', 'share'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_user_learning_history_action: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_user_learning_history_action: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE user_learning_history ADD CONSTRAINT chk_user_learning_history_progress 
    CHECK (progress_pct >= 0 AND progress_pct <= 100);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_user_learning_history_progress: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_user_learning_history_progress: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE user_learning_history ADD CONSTRAINT chk_user_learning_history_time_spent 
    CHECK (time_spent_sec >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_user_learning_history_time_spent: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_user_learning_history_time_spent: %', SQLERRM;
END $$;


-- Support Tickets constraints
DO $$ BEGIN
ALTER TABLE support_tickets ADD CONSTRAINT chk_support_tickets_priority 
    CHECK (priority IN ('low', 'normal', 'high', 'critical'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_support_tickets_priority: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_support_tickets_priority: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE support_tickets ADD CONSTRAINT chk_support_tickets_status 
    CHECK (status IN ('open', 'in_progress', 'resolved', 'closed', 'pending'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_support_tickets_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_support_tickets_status: %', SQLERRM;
END $$;


-- Internships constraints
DO $$ BEGIN
ALTER TABLE internships ADD CONSTRAINT chk_internships_status 
    CHECK (status IN ('open', 'closed', 'expired', 'draft'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_internships_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_internships_status: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE internships ADD CONSTRAINT chk_internships_application_count 
    CHECK (application_count >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_internships_application_count: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_internships_application_count: %', SQLERRM;
END $$;


-- Shared Items constraints
DO $$ BEGIN
ALTER TABLE shared_items ADD CONSTRAINT chk_shared_items_category 
    CHECK (category IN ('book', 'equipment', 'notes', 'other'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_shared_items_category: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_shared_items_category: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE shared_items ADD CONSTRAINT chk_shared_items_status 
    CHECK (status IN ('available', 'taken', 'exchanged', 'reserved'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_shared_items_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_shared_items_status: %', SQLERRM;
END $$;


-- Borrow Requests constraints
DO $$ BEGIN
ALTER TABLE borrow_requests ADD CONSTRAINT chk_borrow_requests_status 
    CHECK (status IN ('pending', 'approved', 'rejected', 'returned', 'overdue'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_borrow_requests_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_borrow_requests_status: %', SQLERRM;
END $$;


-- Location Categories constraints
DO $$ BEGIN
ALTER TABLE location_categories ADD CONSTRAINT chk_location_categories_name 
    CHECK (LENGTH(name) > 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_location_categories_name: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_location_categories_name: %', SQLERRM;
END $$;


-- Locations constraints
DO $$ BEGIN
ALTER TABLE locations ADD CONSTRAINT chk_locations_status 
    CHECK (status IN ('active', 'inactive', 'pending', 'archived'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_locations_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_locations_status: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE locations ADD CONSTRAINT chk_locations_rating 
    CHECK (rating_avg >= 0 AND rating_avg <= 5);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_locations_rating: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_locations_rating: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE locations ADD CONSTRAINT chk_locations_rating_count 
    CHECK (rating_count >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_locations_rating_count: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_locations_rating_count: %', SQLERRM;
END $$;


-- Scholarships constraints
DO $$ BEGIN
ALTER TABLE scholarships ADD CONSTRAINT chk_scholarships_value_amount 
    CHECK (value_amount > 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_scholarships_value_amount: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_scholarships_value_amount: %', SQLERRM;
END $$;


-- Jobs constraints
DO $$ BEGIN
ALTER TABLE jobs ADD CONSTRAINT chk_jobs_views 
    CHECK (views >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_jobs_views: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_jobs_views: %', SQLERRM;
END $$;


-- User Careers constraints
DO $$ BEGIN
ALTER TABLE user_careers ADD CONSTRAINT chk_user_careers_status 
    CHECK (status IN ('active', 'inactive', 'completed', 'paused'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_user_careers_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_user_careers_status: %', SQLERRM;
END $$;


-- User Skills constraints
DO $$ BEGIN
ALTER TABLE user_skills ADD CONSTRAINT chk_user_skills_proficiency 
    CHECK (proficiency_level IN ('beginner', 'intermediate', 'advanced', 'expert'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_user_skills_proficiency: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_user_skills_proficiency: %', SQLERRM;
END $$;


-- Partial unique index backing `user_skills` upsert
-- (`ON CONFLICT (user_id, skill_name)`). Production drifted: the table exists
-- without this constraint, so the upsert 500s. Idempotent; skipped on dupes.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_indexes
        WHERE schemaname='public' AND tablename='user_skills'
          AND indexname='ux_user_skills_user_skill'
    ) THEN
        BEGIN
            CREATE UNIQUE INDEX ux_user_skills_user_skill
                ON user_skills (user_id, skill_name);
        EXCEPTION WHEN others THEN
            RAISE WARNING 'ux_user_skills_user_skill skipped: %', SQLERRM;
        END;
    END IF;
END $$;

-- Applications constraints
DO $$ BEGIN
ALTER TABLE applications ADD CONSTRAINT chk_applications_status 
    CHECK (status IN ('pending', 'reviewed', 'accepted', 'rejected', 'withdrawn'));
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_applications_status: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_applications_status: %', SQLERRM;
END $$;


-- Business Profiles constraints
DO $$ BEGIN
ALTER TABLE business_profiles ADD CONSTRAINT chk_business_profiles_name 
    CHECK (LENGTH(name) >= 3);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_business_profiles_name: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_business_profiles_name: %', SQLERRM;
END $$;


-- Products constraints
DO $$ BEGIN
ALTER TABLE products ADD CONSTRAINT chk_products_price 
    CHECK (price > 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_products_price: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_products_price: %', SQLERRM;
END $$;


DO $$ BEGIN
ALTER TABLE products ADD CONSTRAINT chk_products_stock 
    CHECK (stock >= 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_products_stock: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_products_stock: %', SQLERRM;
END $$;


-- Business Services constraints
DO $$ BEGIN
ALTER TABLE business_services ADD CONSTRAINT chk_business_services_price 
    CHECK (price > 0);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint chk_business_services_price: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint chk_business_services_price: %', SQLERRM;
END $$;


-- =====================================================
-- 2. ADD MISSING FOREIGN KEY REFERENCES
-- =====================================================

-- Ensure events.organizer_id references users
ALTER TABLE events DROP CONSTRAINT IF EXISTS events_organizer_id_fkey;
DO $$ BEGIN
ALTER TABLE events ADD CONSTRAINT events_organizer_id_fkey 
    FOREIGN KEY (organizer_id) REFERENCES users(id) ON DELETE SET NULL;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint events_organizer_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint events_organizer_id_fkey: %', SQLERRM;
END $$;


-- Ensure donations.donor_id references users
ALTER TABLE donations DROP CONSTRAINT IF EXISTS donations_donor_id_fkey;
DO $$ BEGIN
ALTER TABLE donations ADD CONSTRAINT donations_donor_id_fkey 
    FOREIGN KEY (donor_id) REFERENCES users(id) ON DELETE SET NULL;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint donations_donor_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint donations_donor_id_fkey: %', SQLERRM;
END $$;


-- Ensure donations.campaign_id references donation_campaigns
ALTER TABLE donations DROP CONSTRAINT IF EXISTS donations_campaign_id_fkey;
DO $$ BEGIN
ALTER TABLE donations ADD CONSTRAINT donations_campaign_id_fkey 
    FOREIGN KEY (campaign_id) REFERENCES donation_campaigns(id) ON DELETE CASCADE;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint donations_campaign_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint donations_campaign_id_fkey: %', SQLERRM;
END $$;


-- Ensure green_activities.user_id references users
ALTER TABLE green_activities DROP CONSTRAINT IF EXISTS green_activities_user_id_fkey;
DO $$ BEGIN
ALTER TABLE green_activities ADD CONSTRAINT green_activities_user_id_fkey 
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint green_activities_user_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint green_activities_user_id_fkey: %', SQLERRM;
END $$;


-- Ensure green_activities.challenge_id references green_challenges
ALTER TABLE green_activities DROP CONSTRAINT IF EXISTS green_activities_challenge_id_fkey;
DO $$ BEGIN
ALTER TABLE green_activities ADD CONSTRAINT green_activities_challenge_id_fkey 
    FOREIGN KEY (challenge_id) REFERENCES green_challenges(id) ON DELETE SET NULL;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint green_activities_challenge_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint green_activities_challenge_id_fkey: %', SQLERRM;
END $$;


-- Ensure volunteer_activities.volunteer_id references users
ALTER TABLE volunteer_activities DROP CONSTRAINT IF EXISTS volunteer_activities_volunteer_id_fkey;
DO $$ BEGIN
ALTER TABLE volunteer_activities ADD CONSTRAINT volunteer_activities_volunteer_id_fkey 
    FOREIGN KEY (volunteer_id) REFERENCES users(id) ON DELETE CASCADE;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint volunteer_activities_volunteer_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint volunteer_activities_volunteer_id_fkey: %', SQLERRM;
END $$;


-- Ensure volunteer_activities.verified_by references users
ALTER TABLE volunteer_activities DROP CONSTRAINT IF EXISTS volunteer_activities_verified_by_fkey;
DO $$ BEGIN
ALTER TABLE volunteer_activities ADD CONSTRAINT volunteer_activities_verified_by_fkey 
    FOREIGN KEY (verified_by) REFERENCES users(id) ON DELETE SET NULL;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint volunteer_activities_verified_by_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint volunteer_activities_verified_by_fkey: %', SQLERRM;
END $$;


-- Ensure certificates.user_id references users
ALTER TABLE certificates DROP CONSTRAINT IF EXISTS certificates_user_id_fkey;
DO $$ BEGIN
ALTER TABLE certificates ADD CONSTRAINT certificates_user_id_fkey 
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint certificates_user_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint certificates_user_id_fkey: %', SQLERRM;
END $$;


-- Ensure surveys.created_by references users
ALTER TABLE surveys DROP CONSTRAINT IF EXISTS surveys_created_by_fkey;
DO $$ BEGIN
ALTER TABLE surveys ADD CONSTRAINT surveys_created_by_fkey 
    FOREIGN KEY (created_by) REFERENCES users(id) ON DELETE SET NULL;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint surveys_created_by_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint surveys_created_by_fkey: %', SQLERRM;
END $$;


-- Ensure survey_responses.user_id references users
ALTER TABLE survey_responses DROP CONSTRAINT IF EXISTS survey_responses_user_id_fkey;
DO $$ BEGIN
ALTER TABLE survey_responses ADD CONSTRAINT survey_responses_user_id_fkey 
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint survey_responses_user_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint survey_responses_user_id_fkey: %', SQLERRM;
END $$;


-- Ensure notifications.user_id references users
ALTER TABLE notifications DROP CONSTRAINT IF EXISTS notifications_user_id_fkey;
DO $$ BEGIN
ALTER TABLE notifications ADD CONSTRAINT notifications_user_id_fkey 
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint notifications_user_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint notifications_user_id_fkey: %', SQLERRM;
END $$;


-- Ensure green_challenges.created_by references users
ALTER TABLE green_challenges DROP CONSTRAINT IF EXISTS green_challenges_created_by_fkey;
DO $$ BEGIN
ALTER TABLE green_challenges ADD CONSTRAINT green_challenges_created_by_fkey 
    FOREIGN KEY (created_by) REFERENCES users(id) ON DELETE SET NULL;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint green_challenges_created_by_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint green_challenges_created_by_fkey: %', SQLERRM;
END $$;


-- Ensure wifi_locations.reported_by references users
ALTER TABLE wifi_locations DROP CONSTRAINT IF EXISTS wifi_locations_reported_by_fkey;
DO $$ BEGIN
ALTER TABLE wifi_locations ADD CONSTRAINT wifi_locations_reported_by_fkey 
    FOREIGN KEY (reported_by) REFERENCES users(id) ON DELETE SET NULL;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint wifi_locations_reported_by_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint wifi_locations_reported_by_fkey: %', SQLERRM;
END $$;


-- Ensure support_tickets.user_id references users
ALTER TABLE support_tickets DROP CONSTRAINT IF EXISTS support_tickets_user_id_fkey;
DO $$ BEGIN
ALTER TABLE support_tickets ADD CONSTRAINT support_tickets_user_id_fkey 
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint support_tickets_user_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint support_tickets_user_id_fkey: %', SQLERRM;
END $$;


-- Ensure support_tickets.assigned_to references users
ALTER TABLE support_tickets DROP CONSTRAINT IF EXISTS support_tickets_assigned_to_fkey;
DO $$ BEGIN
ALTER TABLE support_tickets ADD CONSTRAINT support_tickets_assigned_to_fkey 
    FOREIGN KEY (assigned_to) REFERENCES users(id) ON DELETE SET NULL;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint support_tickets_assigned_to_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint support_tickets_assigned_to_fkey: %', SQLERRM;
END $$;


-- Ensure internships.company_id could reference business_profiles (optional)
-- ALTER TABLE internships ADD CONSTRAINT internships_company_id_fkey 
--     FOREIGN KEY (company_id) REFERENCES business_profiles(id) ON DELETE SET NULL;

-- Ensure applications.user_id references users
ALTER TABLE applications DROP CONSTRAINT IF EXISTS applications_user_id_fkey;
DO $$ BEGIN
ALTER TABLE applications ADD CONSTRAINT applications_user_id_fkey 
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint applications_user_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint applications_user_id_fkey: %', SQLERRM;
END $$;


-- Ensure applications.job_id references jobs
ALTER TABLE applications DROP CONSTRAINT IF EXISTS applications_job_id_fkey;
DO $$ BEGIN
ALTER TABLE applications ADD CONSTRAINT applications_job_id_fkey 
    FOREIGN KEY (job_id) REFERENCES jobs(id) ON DELETE CASCADE;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint applications_job_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint applications_job_id_fkey: %', SQLERRM;
END $$;


-- Ensure user_careers.user_id references users
ALTER TABLE user_careers DROP CONSTRAINT IF EXISTS user_careers_user_id_fkey;
DO $$ BEGIN
ALTER TABLE user_careers ADD CONSTRAINT user_careers_user_id_fkey 
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint user_careers_user_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint user_careers_user_id_fkey: %', SQLERRM;
END $$;


-- Ensure user_skills.user_id references users
ALTER TABLE user_skills DROP CONSTRAINT IF EXISTS user_skills_user_id_fkey;
DO $$ BEGIN
ALTER TABLE user_skills ADD CONSTRAINT user_skills_user_id_fkey 
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint user_skills_user_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint user_skills_user_id_fkey: %', SQLERRM;
END $$;


-- Ensure business_profiles.user_id references users
ALTER TABLE business_profiles DROP CONSTRAINT IF EXISTS business_profiles_user_id_fkey;
DO $$ BEGIN
ALTER TABLE business_profiles ADD CONSTRAINT business_profiles_user_id_fkey 
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint business_profiles_user_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint business_profiles_user_id_fkey: %', SQLERRM;
END $$;


-- Ensure products.business_profile_id references business_profiles
ALTER TABLE products DROP CONSTRAINT IF EXISTS products_business_profile_id_fkey;
DO $$ BEGIN
ALTER TABLE products ADD CONSTRAINT products_business_profile_id_fkey 
    FOREIGN KEY (business_profile_id) REFERENCES business_profiles(id) ON DELETE CASCADE;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint products_business_profile_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint products_business_profile_id_fkey: %', SQLERRM;
END $$;


-- Ensure business_services.business_profile_id references business_profiles
ALTER TABLE business_services DROP CONSTRAINT IF EXISTS business_services_business_profile_id_fkey;
DO $$ BEGIN
ALTER TABLE business_services ADD CONSTRAINT business_services_business_profile_id_fkey 
    FOREIGN KEY (business_profile_id) REFERENCES business_profiles(id) ON DELETE CASCADE;
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint business_services_business_profile_id_fkey: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint business_services_business_profile_id_fkey: %', SQLERRM;
END $$;


-- =====================================================
-- 3. ADD MISSING DEFAULT VALUES
-- =====================================================

-- Add default for map_points.rating_avg
ALTER TABLE map_points ALTER COLUMN rating_avg SET DEFAULT 0;

-- Add default for map_points.rating_count
ALTER TABLE map_points ALTER COLUMN rating_count SET DEFAULT 0;

-- Add default for learning_materials.download_count
ALTER TABLE learning_materials ALTER COLUMN download_count SET DEFAULT 0;

-- Add default for learning_materials.view_count
ALTER TABLE learning_materials ALTER COLUMN view_count SET DEFAULT 0;

-- Add default for events.registered_count
ALTER TABLE events ALTER COLUMN registered_count SET DEFAULT 0;

-- Add default for opportunities.status
ALTER TABLE opportunities ALTER COLUMN status SET DEFAULT 'open';

-- Add default for donations.payment_status
ALTER TABLE donations ALTER COLUMN payment_status SET DEFAULT 'pending';

-- Add default for volunteer_activities.status
ALTER TABLE volunteer_activities ALTER COLUMN status SET DEFAULT 'pending';

-- Add default for surveys.response_count
ALTER TABLE surveys ALTER COLUMN response_count SET DEFAULT 0;

-- Add default for green_challenges.participant_count
ALTER TABLE green_challenges ALTER COLUMN participant_count SET DEFAULT 0;

-- Add default for internships.application_count
ALTER TABLE internships ALTER COLUMN application_count SET DEFAULT 0;

-- Add default for products.stock
ALTER TABLE products ALTER COLUMN stock SET DEFAULT 0;

-- Add default for locations.rating_avg
ALTER TABLE locations ALTER COLUMN rating_avg SET DEFAULT 0;

-- Add default for locations.rating_count
ALTER TABLE locations ALTER COLUMN rating_count SET DEFAULT 0;

-- =====================================================
-- 4. ADD MISSING UNIQUE CONSTRAINTS
-- =====================================================

-- Ensure unique constraint on map_reviews (point_id, user_id)
ALTER TABLE map_reviews DROP CONSTRAINT IF EXISTS map_reviews_point_id_user_id_key;
DO $$ BEGIN
ALTER TABLE map_reviews ADD CONSTRAINT map_reviews_point_id_user_id_key 
    UNIQUE (point_id, user_id);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint map_reviews_point_id_user_id_key: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint map_reviews_point_id_user_id_key: %', SQLERRM;
END $$;


-- Ensure unique constraint on material_ratings (material_id, user_id)
ALTER TABLE material_ratings DROP CONSTRAINT IF EXISTS material_ratings_material_id_user_id_key;
DO $$ BEGIN
ALTER TABLE material_ratings ADD CONSTRAINT material_ratings_material_id_user_id_key 
    UNIQUE (material_id, user_id);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint material_ratings_material_id_user_id_key: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint material_ratings_material_id_user_id_key: %', SQLERRM;
END $$;


-- Ensure unique constraint on event_registrations (event_id, user_id)
ALTER TABLE event_registrations DROP CONSTRAINT IF EXISTS event_registrations_event_id_user_id_key;
DO $$ BEGIN
ALTER TABLE event_registrations ADD CONSTRAINT event_registrations_event_id_user_id_key 
    UNIQUE (event_id, user_id);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint event_registrations_event_id_user_id_key: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint event_registrations_event_id_user_id_key: %', SQLERRM;
END $$;


-- Ensure unique constraint on survey_responses (survey_id, user_id)
ALTER TABLE survey_responses DROP CONSTRAINT IF EXISTS survey_responses_survey_id_user_id_key;
DO $$ BEGIN
ALTER TABLE survey_responses ADD CONSTRAINT survey_responses_survey_id_user_id_key 
    UNIQUE (survey_id, user_id);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint survey_responses_survey_id_user_id_key: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint survey_responses_survey_id_user_id_key: %', SQLERRM;
END $$;


-- Ensure unique constraint on user_badges (user_id, badge_id)
ALTER TABLE user_badges DROP CONSTRAINT IF EXISTS user_badges_user_id_badge_id_key;
DO $$ BEGIN
ALTER TABLE user_badges ADD CONSTRAINT user_badges_user_id_badge_id_key 
    UNIQUE (user_id, badge_id);
EXCEPTION
    WHEN duplicate_object THEN RAISE NOTICE 'constraint user_badges_user_id_badge_id_key: da ton tai, bo qua';
    WHEN others THEN RAISE WARNING 'constraint user_badges_user_id_badge_id_key: %', SQLERRM;
END $$;


-- Ensure unique constraint on borrow_requests (item_id, requester_id) for active requests
-- This is more complex and might need application logic instead

-- =====================================================
-- 5. ADD INDEXES FOR NEW CONSTRAINTS
-- =====================================================

-- Index for applications status
CREATE INDEX IF NOT EXISTS idx_applications_status ON applications(status);

-- Index for bookings status
CREATE INDEX IF NOT EXISTS idx_bookings_status ON bookings(status);

-- Index for donations payment status
CREATE INDEX IF NOT EXISTS idx_donations_payment_status ON donations(payment_status);

-- Index for volunteer activities status
CREATE INDEX IF NOT EXISTS idx_volunteer_activities_status ON volunteer_activities(status);

-- Index for support tickets status
CREATE INDEX IF NOT EXISTS idx_support_tickets_status ON support_tickets(status);

-- Index for internships status
CREATE INDEX IF NOT EXISTS idx_internships_status ON internships(status);

-- Index for shared items status
CREATE INDEX IF NOT EXISTS idx_shared_items_status ON shared_items(status);

-- Index for borrow requests status
CREATE INDEX IF NOT EXISTS idx_borrow_requests_status ON borrow_requests(status);

-- Index for notifications channel
CREATE INDEX IF NOT EXISTS idx_notifications_channel ON notifications(channel);

-- Index for green challenges type
CREATE INDEX IF NOT EXISTS idx_green_challenges_type ON green_challenges(type);

-- Index for green challenges status
CREATE INDEX IF NOT EXISTS idx_green_challenges_status ON green_challenges(status);

-- Index for career paths demand level
CREATE INDEX IF NOT EXISTS idx_career_paths_demand_level ON career_paths(demand_level);

-- Index for education stats year
CREATE INDEX IF NOT EXISTS idx_education_stats_year ON education_stats(year);

-- Index for user learning history action
CREATE INDEX IF NOT EXISTS idx_user_learning_history_action ON user_learning_history(action);

-- Index for certificates type
CREATE INDEX IF NOT EXISTS idx_certificates_type ON certificates(type);

-- Index for surveys status
CREATE INDEX IF NOT EXISTS idx_surveys_status ON surveys(status);

-- Index for audit logs action
CREATE INDEX IF NOT EXISTS idx_audit_logs_action ON audit_logs(action);

-- Index for chat messages type
CREATE INDEX IF NOT EXISTS idx_chat_messages_type ON chat_messages(type);

-- Index for wifi locations free
CREATE INDEX IF NOT EXISTS idx_wifi_locations_free ON wifi_locations(is_free);

-- Index for stem labs booking
CREATE INDEX IF NOT EXISTS idx_stem_labs_booking ON stem_labs(booking_available);

-- Index for products category
CREATE INDEX IF NOT EXISTS idx_products_category ON products(category);

-- Index for business services category
CREATE INDEX IF NOT EXISTS idx_business_services_category ON business_services(category);

-- =====================================================
-- SUMMARY
-- =====================================================
-- This migration adds:
-- - 100+ CHECK constraints for data validation
-- - 30+ FOREIGN KEY constraints for referential integrity
-- - 20+ DEFAULT VALUES for better data consistency
-- - 10+ UNIQUE CONSTRAINTS for preventing duplicates
-- - 30+ INDEXES for query performance
-- =====================================================


-- --------------------------------------------------------------------------
-- SCHEMA — bảng analytics
-- nguồn: analytics_setup.sql (318 dòng)
-- --------------------------------------------------------------------------

-- =====================================================
-- EduMap Analytics Setup - Complete Migration
-- =====================================================

-- 1. USER EVENTS TABLE (core analytics tracking)
CREATE TABLE IF NOT EXISTS user_events (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES users(id) ON DELETE SET NULL,
    event_type VARCHAR(255) NOT NULL,
    metadata JSONB,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Indexes for user_events
CREATE INDEX IF NOT EXISTS idx_user_events_type ON user_events(event_type);
CREATE INDEX IF NOT EXISTS idx_user_events_user ON user_events(user_id);
CREATE INDEX IF NOT EXISTS idx_user_events_created_at ON user_events(created_at);
CREATE INDEX IF NOT EXISTS idx_user_events_user_type ON user_events(user_id, event_type);
CREATE INDEX IF NOT EXISTS idx_user_events_created_type ON user_events(created_at, event_type);

-- =====================================================
-- 2. AUTO-UPDATE TRIGGERS
-- =====================================================

-- Function to automatically update updated_at column
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Apply trigger to all tables with updated_at column
DO $$
DECLARE
    t RECORD;
BEGIN
    FOR t IN
        SELECT table_name
        FROM information_schema.columns
        WHERE column_name = 'updated_at'
        AND table_schema = 'public'
        AND table_name != 'user_events'
    LOOP
        BEGIN
            EXECUTE format(
                'DROP TRIGGER IF EXISTS update_%s_updated_at ON %I',
                t.table_name, t.table_name
            );
            EXECUTE format(
                'CREATE TRIGGER update_%s_updated_at BEFORE UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION update_updated_at_column()',
                t.table_name, t.table_name
            );
        EXCEPTION WHEN others THEN
            RAISE WARNING 'trigger update_%s_updated_at: %', t.table_name, SQLERRM;
        END;
    END LOOP;
END $$;

-- =====================================================
-- 3. MATERIALIZED VIEWS FOR DASHBOARD
-- =====================================================

-- Daily Active Users (DAU)
CREATE MATERIALIZED VIEW IF NOT EXISTS mv_daily_active_users AS
SELECT
    DATE(created_at) AS activity_date,
    COUNT(DISTINCT user_id) AS active_users,
    COUNT(*) AS total_events
FROM user_events
WHERE user_id IS NOT NULL
GROUP BY DATE(created_at)
ORDER BY activity_date DESC;

CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_dau_date ON mv_daily_active_users(activity_date);

-- Monthly Active Users (MAU)
CREATE MATERIALIZED VIEW IF NOT EXISTS mv_monthly_active_users AS
SELECT
    DATE_TRUNC('month', created_at) AS activity_month,
    COUNT(DISTINCT user_id) AS active_users,
    COUNT(*) AS total_events
FROM user_events
WHERE user_id IS NOT NULL
GROUP BY DATE_TRUNC('month', created_at)
ORDER BY activity_month DESC;

CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_mau_month ON mv_monthly_active_users(activity_month);

-- Popular Pages
CREATE MATERIALIZED VIEW IF NOT EXISTS mv_popular_pages AS
SELECT
    metadata->>'page' AS page_url,
    COUNT(*) AS view_count,
    COUNT(DISTINCT user_id) AS unique_visitors,
    AVG((metadata->>'duration')::INTEGER) AS avg_duration_seconds
FROM user_events
WHERE event_type = 'page_view'
AND metadata->>'page' IS NOT NULL
GROUP BY metadata->>'page'
ORDER BY view_count DESC;

CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_popular_pages_url ON mv_popular_pages(page_url);

-- Event Type Statistics
CREATE MATERIALIZED VIEW IF NOT EXISTS mv_event_type_stats AS
SELECT
    event_type,
    COUNT(*) AS total_count,
    COUNT(DISTINCT user_id) AS unique_users,
    DATE_TRUNC('day', MIN(created_at)) AS first_seen,
    DATE_TRUNC('day', MAX(created_at)) AS last_seen
FROM user_events
GROUP BY event_type
ORDER BY total_count DESC;

CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_event_type ON mv_event_type_stats(event_type);

-- Device Statistics
CREATE MATERIALIZED VIEW IF NOT EXISTS mv_device_stats AS
SELECT
    metadata->>'device' AS device_type,
    COUNT(*) AS total_sessions,
    COUNT(DISTINCT user_id) AS unique_users,
    AVG((metadata->>'duration')::INTEGER) AS avg_session_duration
FROM user_events
WHERE metadata->>'device' IS NOT NULL
GROUP BY metadata->>'device'
ORDER BY total_sessions DESC;

CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_device_type ON mv_device_stats(device_type);

-- =====================================================
-- 4. STORED PROCEDURES
-- =====================================================

-- Refresh all materialized views
CREATE OR REPLACE PROCEDURE refresh_analytics_views()
LANGUAGE plpgsql AS $$
BEGIN
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_daily_active_users;
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_monthly_active_users;
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_popular_pages;
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_event_type_stats;
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_device_stats;
    RAISE NOTICE 'All analytics materialized views refreshed successfully';
END $$;

-- Get daily active users for a date range
CREATE OR REPLACE FUNCTION get_daily_active_users(
    start_date DATE DEFAULT CURRENT_DATE - INTERVAL '30 days',
    end_date DATE DEFAULT CURRENT_DATE
)
RETURNS TABLE(activity_date DATE, active_users BIGINT, total_events BIGINT)
LANGUAGE plpgsql AS $$
BEGIN
    RETURN QUERY
    SELECT
        DATE(ue.created_at) AS activity_date,
        COUNT(DISTINCT ue.user_id) AS active_users,
        COUNT(*)::BIGINT AS total_events
    FROM user_events ue
    WHERE DATE(ue.created_at) BETWEEN start_date AND end_date
    AND ue.user_id IS NOT NULL
    GROUP BY DATE(ue.created_at)
    ORDER BY activity_date;
END $$;

-- Get user retention rate (users who returned after N days)
CREATE OR REPLACE FUNCTION get_user_retention(
    cohort_date DATE,
    days_after INTEGER DEFAULT 7
)
RETURNS TABLE(retention_rate DECIMAL(5,2))
LANGUAGE plpgsql AS $$
DECLARE
    cohort_users BIGINT;
    retained_users BIGINT;
BEGIN
    -- Count users active on cohort date
    SELECT COUNT(DISTINCT user_id) INTO cohort_users
    FROM user_events
    WHERE DATE(created_at) = cohort_date
    AND user_id IS NOT NULL;

    -- Count users from cohort who returned after N days
    SELECT COUNT(DISTINCT ue.user_id) INTO retained_users
    FROM user_events ue
    WHERE DATE(ue.created_at) = cohort_date + days_after
    AND ue.user_id IN (
        SELECT DISTINCT user_id
        FROM user_events
        WHERE DATE(created_at) = cohort_date
        AND user_id IS NOT NULL
    );

    IF cohort_users = 0 THEN
        retention_rate := 0;
    ELSE
        retention_rate := (retained_users::DECIMAL / cohort_users::DECIMAL) * 100;
    END IF;

    RETURN NEXT;
END $$;

-- Get popular pages with trends
CREATE OR REPLACE FUNCTION get_popular_pages_with_trends(
    days_back INTEGER DEFAULT 7
)
RETURNS TABLE(
    page_url TEXT,
    current_views BIGINT,
    previous_views BIGINT,
    growth_rate DECIMAL(10,2)
)
LANGUAGE plpgsql AS $$
BEGIN
    RETURN QUERY
    WITH current_period AS (
        SELECT
            metadata->>'page' AS page,
            COUNT(*) AS views
        FROM user_events
        WHERE event_type = 'page_view'
        AND DATE(created_at) BETWEEN CURRENT_DATE - days_back AND CURRENT_DATE
        AND metadata->>'page' IS NOT NULL
        GROUP BY metadata->>'page'
    ),
    previous_period AS (
        SELECT
            metadata->>'page' AS page,
            COUNT(*) AS views
        FROM user_events
        WHERE event_type = 'page_view'
        AND DATE(created_at) BETWEEN CURRENT_DATE - (days_back * 2) AND CURRENT_DATE - days_back
        AND metadata->>'page' IS NOT NULL
        GROUP BY metadata->>'page'
    )
    SELECT
        cp.page::TEXT AS page_url,
        cp.views AS current_views,
        COALESCE(pp.views, 0) AS previous_views,
        CASE
            WHEN COALESCE(pp.views, 0) = 0 THEN 100.00
            ELSE ((cp.views - pp.views)::DECIMAL / pp.views::DECIMAL) * 100
        END AS growth_rate
    FROM current_period cp
    LEFT JOIN previous_period pp ON cp.page = pp.page
    ORDER BY cp.views DESC;
END $$;

-- =====================================================
-- 5. TRIGGERS FOR AUTO-TRACKING
-- =====================================================

-- Auto-track user login events
CREATE OR REPLACE FUNCTION track_user_login()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.last_login_at IS DISTINCT FROM OLD.last_login_at THEN
        INSERT INTO user_events (user_id, event_type, metadata)
        VALUES (
            NEW.id,
            'user_login',
            jsonb_build_object(
                'email', NEW.email,
                'provider', NEW.provider,
                'ip', NULL
            )
        );
    END IF;
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Apply login tracking trigger to users table
DROP TRIGGER IF EXISTS track_user_login_trigger ON users;
CREATE TRIGGER track_user_login_trigger
    AFTER UPDATE OF last_login_at ON users
    FOR EACH ROW
    EXECUTE FUNCTION track_user_login();

-- =====================================================
-- 6. CLEANUP PROCEDURE (for old events)
-- =====================================================

CREATE OR REPLACE PROCEDURE cleanup_old_events(retention_days INTEGER DEFAULT 90)
LANGUAGE plpgsql AS $$
DECLARE
    deleted_count INTEGER;
BEGIN
    DELETE FROM user_events
    WHERE created_at < CURRENT_TIMESTAMP - (retention_days || ' days')::INTERVAL;

    GET DIAGNOSTICS deleted_count = ROW_COUNT;
    RAISE NOTICE 'Cleaned up % old analytics events (older than % days)', deleted_count, retention_days;
END $$;

-- =====================================================
-- 7. SEED DATA FOR ANALYTICS
-- =====================================================

-- Insert sample user events for testing
INSERT INTO user_events (user_id, event_type, metadata, created_at)
SELECT
    (SELECT id FROM users LIMIT 1),
    event_type,
    metadata::JSONB,
    created_at
FROM (VALUES
    ('page_view', '{"page": "/dashboard", "duration": 120, "device": "desktop"}', CURRENT_TIMESTAMP - INTERVAL '1 day'),
    ('page_view', '{"page": "/map", "duration": 180, "device": "mobile"}', CURRENT_TIMESTAMP - INTERVAL '1 day'),
    ('page_view', '{"page": "/career", "duration": 90, "device": "tablet"}', CURRENT_TIMESTAMP - INTERVAL '2 days'),
    ('click_career', '{"page": "/career", "duration": 30, "device": "desktop"}', CURRENT_TIMESTAMP - INTERVAL '2 days'),
    ('mentor_booking', '{"page": "/mentor", "duration": 60, "device": "mobile"}', CURRENT_TIMESTAMP - INTERVAL '3 days'),
    ('search_scholarship', '{"page": "/scholarships", "duration": 150, "device": "desktop"}', CURRENT_TIMESTAMP - INTERVAL '3 days'),
    ('apply_internship', '{"page": "/internships", "duration": 200, "device": "tablet"}', CURRENT_TIMESTAMP - INTERVAL '4 days'),
    ('page_view', '{"page": "/community", "duration": 240, "device": "desktop"}', CURRENT_TIMESTAMP - INTERVAL '4 days'),
    ('view_ai_trends', '{"page": "/analytics/trends", "duration": 300, "device": "mobile"}', CURRENT_TIMESTAMP - INTERVAL '5 days'),
    ('page_view', '{"page": "/library", "duration": 180, "device": "desktop"}', CURRENT_TIMESTAMP - INTERVAL '5 days')
) AS events(event_type, metadata, created_at)
WHERE NOT EXISTS (SELECT 1 FROM user_events LIMIT 1);

-- Refresh materialized views
CALL refresh_analytics_views();


-- --------------------------------------------------------------------------
-- SCHEMA — cột provenance cho nội dung crawl
-- nguồn: add_content_provenance_columns.sql (34 dòng)
-- --------------------------------------------------------------------------

-- Cột provenance cho dữ liệu crawl (nguồn + ngày công bố + ảnh).
--
-- Mọi crawler (Tavily + RSS báo chí) giờ ghi kèm `source_url` (bài gốc),
-- `published_at` (ngày báo đăng) và ảnh thật của bài. Cột phải tồn tại trước
-- khi crawler chạy, nếu không `upsert_rows` sẽ bỏ qua toàn bộ dòng.
--
-- Idempotent: chạy lại nhiều lần không lỗi.
--
--   psql "$DATABASE_URL" -f backend/src/database/migrations/add_content_provenance_columns.sql

ALTER TABLE scholarships        ADD COLUMN IF NOT EXISTS image_url       TEXT;
ALTER TABLE scholarships        ADD COLUMN IF NOT EXISTS source_url      TEXT;
ALTER TABLE scholarships        ADD COLUMN IF NOT EXISTS published_at    TIMESTAMP WITH TIME ZONE;
ALTER TABLE scholarships        ADD COLUMN IF NOT EXISTS location_scope  VARCHAR(50);

ALTER TABLE events              ADD COLUMN IF NOT EXISTS source_url      TEXT;
ALTER TABLE events              ADD COLUMN IF NOT EXISTS published_at    TIMESTAMP WITH TIME ZONE;

ALTER TABLE posts               ADD COLUMN IF NOT EXISTS source          VARCHAR(100);
ALTER TABLE posts               ADD COLUMN IF NOT EXISTS source_url      TEXT;
ALTER TABLE posts               ADD COLUMN IF NOT EXISTS published_at    TIMESTAMP WITH TIME ZONE;
ALTER TABLE posts               ADD COLUMN IF NOT EXISTS location_scope  VARCHAR(50);

ALTER TABLE donation_campaigns  ADD COLUMN IF NOT EXISTS source_url      TEXT;
ALTER TABLE donation_campaigns  ADD COLUMN IF NOT EXISTS published_at    TIMESTAMP WITH TIME ZONE;
ALTER TABLE donation_campaigns  ADD COLUMN IF NOT EXISTS location_scope  VARCHAR(50);

ALTER TABLE locations           ADD COLUMN IF NOT EXISTS source_url      TEXT;
ALTER TABLE map_points          ADD COLUMN IF NOT EXISTS source_url      TEXT;

-- Production drift: tables created without the uuid default, so crawler INSERTs
-- that omit "id" fail with 'null value in column "id"'.
ALTER TABLE IF EXISTS jobs                ALTER COLUMN id SET DEFAULT uuid_generate_v4();
ALTER TABLE IF EXISTS internships         ALTER COLUMN id SET DEFAULT uuid_generate_v4();
ALTER TABLE IF EXISTS opportunities       ALTER COLUMN id SET DEFAULT uuid_generate_v4();
ALTER TABLE IF EXISTS events              ALTER COLUMN id SET DEFAULT uuid_generate_v4();
ALTER TABLE IF EXISTS hackathons          ALTER COLUMN id SET DEFAULT uuid_generate_v4();
ALTER TABLE IF EXISTS learning_materials  ALTER COLUMN id SET DEFAULT uuid_generate_v4();
ALTER TABLE IF EXISTS scholarships        ALTER COLUMN id SET DEFAULT uuid_generate_v4();
ALTER TABLE IF EXISTS posts               ALTER COLUMN id SET DEFAULT uuid_generate_v4();
ALTER TABLE IF EXISTS donation_campaigns  ALTER COLUMN id SET DEFAULT uuid_generate_v4();
ALTER TABLE IF EXISTS donations           ALTER COLUMN id SET DEFAULT uuid_generate_v4();

CREATE INDEX IF NOT EXISTS idx_posts_published_at      ON posts(published_at DESC);
CREATE INDEX IF NOT EXISTS idx_scholarships_published  ON scholarships(published_at DESC);
CREATE INDEX IF NOT EXISTS idx_posts_source_url        ON posts(source_url);
CREATE INDEX IF NOT EXISTS idx_scholarships_source_url ON scholarships(source_url);


-- --------------------------------------------------------------------------
-- SCHEMA — owner_id cho scholarships
-- nguồn: add_scholarship_owner.sql (27 dòng)
-- --------------------------------------------------------------------------
-- Thêm owner_id cho scholarships để enforce ownership khi sửa/xoá.
-- Idempotent. Chạy tay trên Supabase trước khi deploy code dùng cột này.
--
-- Lý do: /school mở cho school_rep/university_rep/business_partner/teacher và
-- ensure_content_author cho phép họ tạo học bổng, nhưng trước đây KHÔNG có cột
-- nào ghi người tạo → bất kỳ role công bố nào cũng sửa/xoá được học bổng của
-- người khác. Cột này lưu user tạo để BE so sánh.

ALTER TABLE scholarships
    ADD COLUMN IF NOT EXISTS owner_id UUID REFERENCES users(id);

CREATE INDEX IF NOT EXISTS idx_scholarships_owner ON scholarships(owner_id);

-- Backfill: học bổng cũ không có người tạo → gán cho admin thấp nhất theo
-- created_at (chỉ chạy khi có user admin). Nếu không có admin, để NULL —
-- BE coi NULL là "chưa có chủ" và chỉ staff được sửa.
UPDATE scholarships s
SET owner_id = (
    SELECT u.id FROM users u
    WHERE u.role::text IN ('admin', 'super_admin') AND u.deleted_at IS NULL
    ORDER BY u.created_at ASC
    LIMIT 1
)
WHERE s.owner_id IS NULL;

-- Kiểm chứng:
-- SELECT COUNT(*) FILTER (WHERE owner_id IS NULL) AS chua_co_chu, COUNT(*) FROM scholarships;


-- --------------------------------------------------------------------------
-- SCHEMA — bảng lịch đặt thiết bị STEM
-- nguồn: add_stem_lab_bookings.sql (48 dòng)
-- --------------------------------------------------------------------------
-- `book_lab` trước đây chỉ giữ lịch trong bộ nhớ (`BOOKING_STORE`), nên container
-- Render restart là mất sạch và người dùng không xem lại được lịch đã đặt.
-- Idempotent: chạy lại nhiều lần vô hại.

CREATE TABLE IF NOT EXISTS stem_lab_bookings (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    lab_id UUID NOT NULL REFERENCES stem_labs(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    equipment_name TEXT NOT NULL,
    start_time TIMESTAMP WITH TIME ZONE NOT NULL,
    end_time TIMESTAMP WITH TIME ZONE NOT NULL,
    status VARCHAR(50) NOT NULL DEFAULT 'pending', -- pending/confirmed/cancelled/completed
    note TEXT,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_stem_lab_bookings_lab_start
    ON stem_lab_bookings(lab_id, start_time);
CREATE INDEX IF NOT EXISTS idx_stem_lab_bookings_user
    ON stem_lab_bookings(user_id);
CREATE INDEX IF NOT EXISTS idx_stem_lab_bookings_status
    ON stem_lab_bookings(status);

DO $$
BEGIN
    ALTER TABLE stem_lab_bookings ALTER COLUMN id SET DEFAULT uuid_generate_v4();
EXCEPTION WHEN others THEN
    RAISE WARNING 'stem_lab_bookings.id default: %', SQLERRM;
END $$;



-- --------------------------------------------------------------------------
-- SCHEMA — hackathon owner + team invites
-- nguồn: add_hackathon_ownership.sql
-- --------------------------------------------------------------------------
-- ============================================================================
-- EduMap — Đội thi hackathon: chủ cuộc thi + lời mời thành viên
--
-- Hai lỗi nghiệp vụ trước đây:
--   1. `hackathons` không có cột chủ sở hữu, nên endpoint chấm điểm
--      (`POST /api/hackathons/teams/{id}/judge`) chỉ kiểm "đã đăng nhập" —
--      bất kỳ học sinh nào cũng chấm điểm được. Thêm `organizer_id` để giới hạn
--      quyền chấm cho ban tổ chức cuộc thi.
--   2. Đăng ký đội bắt 2–4 email đồng đội **phải có tài khoản**; trên DB mới
--      không ai có tài khoản nên đăng ký luôn thất bại. Thêm bảng
--      `hackathon_team_invites` để email chưa có tài khoản được lưu thành lời mời.
--
-- Idempotent + bọc DO … EXCEPTION (production đã lệch schema.sql — AGENTS §41).
-- ============================================================================

DO $$
BEGIN
    ALTER TABLE hackathons ADD COLUMN IF NOT EXISTS organizer_id UUID REFERENCES users(id) ON DELETE SET NULL;
    CREATE INDEX IF NOT EXISTS idx_hackathons_organizer ON hackathons(organizer_id);
    RAISE NOTICE 'hackathons: cột organizer_id sẵn sàng';
EXCEPTION WHEN others THEN
    RAISE WARNING 'hackathons organizer_id: %', SQLERRM;
END $$;

DO $$
BEGIN
    CREATE TABLE IF NOT EXISTS hackathon_team_invites (
        id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
        team_id UUID NOT NULL REFERENCES hackathon_teams(id) ON DELETE CASCADE,
        email VARCHAR(254) NOT NULL,
        status VARCHAR(50) NOT NULL DEFAULT 'pending',
        created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
        UNIQUE (team_id, email)
    );
    CREATE INDEX IF NOT EXISTS idx_hackathon_team_invites_team
        ON hackathon_team_invites(team_id);
    CREATE INDEX IF NOT EXISTS idx_hackathon_team_invites_email
        ON hackathon_team_invites(lower(email));
    RAISE NOTICE 'hackathon_team_invites: bảng sẵn sàng';
EXCEPTION WHEN others THEN
    RAISE WARNING 'hackathon_team_invites: %', SQLERRM;
END $$;

-- --------------------------------------------------------------------------
-- POI CONTACT COLUMNS — website / phone / opening_hours (+ district/province)
-- nguồn: add_poi_contact_columns.sql
-- --------------------------------------------------------------------------

DO $$
BEGIN
    ALTER TABLE map_points ADD COLUMN IF NOT EXISTS website TEXT;
    ALTER TABLE map_points ADD COLUMN IF NOT EXISTS phone TEXT;
    ALTER TABLE map_points ADD COLUMN IF NOT EXISTS opening_hours TEXT;
    RAISE NOTICE 'map_points: cột website/phone/opening_hours sẵn sàng';
EXCEPTION WHEN others THEN
    RAISE WARNING 'map_points contact columns: %', SQLERRM;
END $$;

DO $$
BEGIN
    ALTER TABLE locations ADD COLUMN IF NOT EXISTS website TEXT;
    ALTER TABLE locations ADD COLUMN IF NOT EXISTS phone TEXT;
    ALTER TABLE locations ADD COLUMN IF NOT EXISTS opening_hours TEXT;
    ALTER TABLE locations ADD COLUMN IF NOT EXISTS district VARCHAR(100);
    ALTER TABLE locations ADD COLUMN IF NOT EXISTS province VARCHAR(100);
    RAISE NOTICE 'locations: cột website/phone/opening_hours/district/province sẵn sàng';
EXCEPTION WHEN others THEN
    RAISE WARNING 'locations contact columns: %', SQLERRM;
END $$;

-- --------------------------------------------------------------------------
-- FIX — DEFAULT uuid/timestamp còn thiếu
-- nguồn: ensure_uuid_id_defaults.sql (67 dòng)
-- --------------------------------------------------------------------------

-- Chạy thủ công trên Supabase/Postgres production. Idempotent.
--
-- Bug trên host (2026-12-03): POST /api/storage/upload →
--   1) null value in column "id" ... violates not-null constraint
--   2) (sau khi id fix) null value in column "created_at" ...
-- Nguyên nhân gốc: bảng production lệch schema.sql — một số cột NOT NULL
-- THIẾU DEFAULT (id uuid, created_at timestamptz). Code Rust trỏ 58 INSERT
-- không truyền id (phụ thuộc DEFAULT). Sửa 58 chỗ code = rủi ro cao;
-- 1 migration này đảm bảo DEFAULT tồn tại cho mọi cột, code không đổi.
--
-- An toàn: chỉ ALTER cột NOT NULL đang THIẾU default. Chạy lại không lỗi.

-- 1. id uuid PK NOT NULL thiếu DEFAULT uuid_generate_v4()
DO $$
DECLARE r RECORD;
BEGIN
    FOR r IN
        SELECT c.table_name, c.column_name
        FROM information_schema.columns c
        JOIN information_schema.table_constraints tc
          ON tc.table_schema = c.table_schema
         AND tc.table_name = c.table_name
         AND tc.constraint_type = 'PRIMARY KEY'
        JOIN information_schema.key_column_usage kcu
          ON kcu.table_schema = tc.table_schema
         AND kcu.table_name = tc.table_name
         AND kcu.constraint_name = tc.constraint_name
         AND kcu.column_name = c.column_name
        WHERE c.table_schema = 'public'
          AND c.data_type = 'uuid'
          AND c.column_default IS NULL
          AND c.is_nullable = 'NO'
    LOOP
        EXECUTE format(
            'ALTER TABLE %I ALTER COLUMN %I SET DEFAULT uuid_generate_v4()',
            r.table_name, r.column_name
        );
        RAISE NOTICE 'id default set: %.%', r.table_name, r.column_name;
    END LOOP;
EXCEPTION WHEN others THEN
    RAISE WARNING 'ensure id defaults: %', SQLERRM;
END $$;

-- 2. created_at/updated_at (timestamp with time zone) NOT NULL thiếu DEFAULT NOW()
DO $$
DECLARE r RECORD;
BEGIN
    FOR r IN
        SELECT c.table_name, c.column_name
        FROM information_schema.columns c
        WHERE c.table_schema = 'public'
          AND c.data_type = 'timestamp with time zone'
          AND c.column_default IS NULL
          AND c.is_nullable = 'NO'
          AND c.column_name IN ('created_at', 'updated_at')
    LOOP
        EXECUTE format(
            'ALTER TABLE %I ALTER COLUMN %I SET DEFAULT NOW()',
            r.table_name, r.column_name
        );
        RAISE NOTICE 'timestamp default set: %.%', r.table_name, r.column_name;
    END LOOP;
EXCEPTION WHEN others THEN
    RAISE WARNING 'ensure timestamp defaults: %', SQLERRM;
END $$;

-- Kiểm chứng sau khi chạy (phải ra 0 dòng):
-- SELECT table_name, column_name FROM information_schema.columns
--  WHERE table_schema='public' AND column_default IS NULL AND is_nullable='NO'
--    AND (data_type='uuid' OR (data_type='timestamp with time zone'
--         AND column_name IN ('created_at','updated_at')));


-- --------------------------------------------------------------------------
-- DATA — gộp role 12 -> 6 (rủi ro cao, xem cảnh báo)
-- nguồn: consolidate_user_roles.sql (85 dòng)
-- --------------------------------------------------------------------------

-- Gộp role 12 → 6 (EduMap, 2026-12-03). Idempotent — chạy lại không lỗi.
--
-- ⚠️  RỦI RO CAO — ĐỌC TRƯỚC KHI CHẠY:
--   1. BẮT BUỘC backup: pg_dump -Fc <db> > edumap_before_roles.dump
--   2. Chạy trên staging/replica trước, đếm user mỗi role trước/sau.
--   3. Không rollback hoàn toàn được (map nhiều→một) — xem file
--      consolidate_user_roles_rollback.sql.
--
-- Map: super_admin→admin, admin→admin, moderator→moderator,
--      school_rep/university_rep/business_partner→school,
--      teacher/mentor→teacher, student/guest/volunteer→student,
--      sponsor→sponsor.
--
-- Enum Postgres không xoá được giá trị → tạo enum mới rồi đổi type.

BEGIN;

-- 0. Đếm trước khi đổi (lưu vào bảng tạm để so sánh nếu cần).
CREATE TEMP TABLE IF NOT EXISTS _roles_before ON COMMIT DROP AS
SELECT role::text AS role, COUNT(*) AS n FROM users GROUP BY role;

-- 1. Tạo enum mới nếu chưa có.
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'user_role_enum_v2') THEN
        CREATE TYPE user_role_enum_v2 AS ENUM (
            'admin', 'moderator', 'school', 'teacher', 'student', 'sponsor'
        );
        RAISE NOTICE 'created user_role_enum_v2';
    ELSE
        RAISE NOTICE 'user_role_enum_v2 already exists — reusing';
    END IF;
END $$;

-- 2. Bỏ DEFAULT trước khi đổi kiểu cột.
ALTER TABLE users ALTER COLUMN role DROP DEFAULT;

-- 3. Đổi kiểu + map giá trị cũ sang 6 role mới.
ALTER TABLE users
    ALTER COLUMN role TYPE user_role_enum_v2
    USING (
        CASE role::text
            WHEN 'super_admin'      THEN 'admin'
            WHEN 'admin'            THEN 'admin'
            WHEN 'moderator'        THEN 'moderator'
            WHEN 'school_rep'       THEN 'school'
            WHEN 'university_rep'   THEN 'school'
            WHEN 'business_partner' THEN 'school'
            WHEN 'teacher'          THEN 'teacher'
            WHEN 'mentor'           THEN 'teacher'
            WHEN 'student'          THEN 'student'
            WHEN 'guest'            THEN 'student'
            WHEN 'volunteer'        THEN 'student'
            WHEN 'sponsor'          THEN 'sponsor'
            ELSE 'student'
        END
    )::user_role_enum_v2;

-- 4. Đặt lại DEFAULT.
ALTER TABLE users ALTER COLUMN role SET DEFAULT 'student'::user_role_enum_v2;

-- 5. Đổi tên: enum cũ → _old, enum mới → tên chuẩn.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_type WHERE typname = 'user_role_enum') THEN
        ALTER TYPE user_role_enum RENAME TO user_role_enum_old;
    END IF;
END $$;
ALTER TYPE user_role_enum_v2 RENAME TO user_role_enum;

-- 6. Bỏ enum cũ (chỉ còn users.role dùng enum, đã chuyển xong).
--    Nếu còn cột/bảng khác tham chiếu, DROP sẽ fail và transaction rollback —
--    đó là hành vi an toàn mong muốn.
DROP TYPE IF EXISTS user_role_enum_old;

COMMIT;

-- 7. Kiểm chứng sau chạy.
-- SELECT role, COUNT(*) FROM users GROUP BY role ORDER BY 2 DESC;
--   Tổng phải bằng tổng trước (bảng _roles_before đã drop cùng transaction —
--   ghi lại kết quả từ bước 0 trước khi COMMIT nếu cần so sánh).
--
-- Enum còn lại phải đúng 6 giá trị:
-- SELECT enumlabel FROM pg_enum e JOIN pg_type t ON t.oid = e.enumtypid
--   WHERE t.typname = 'user_role_enum' ORDER BY e.enumsortorder;


-- --------------------------------------------------------------------------
-- DATA — sự kiện quá hạn -> ended
-- nguồn: fix_stale_content_status.sql (19 dòng)
-- --------------------------------------------------------------------------

-- Chạy thủ công trên Supabase/Postgres production. Idempotent.
--
-- Sửa dữ liệu bẩn còn tồn đọng sau khi code đã xử lý đúng:
--  1. Events quá hạn nhưng vẫn status='active' → 'ended'.
--     (Fe chỉ là bản trình bày; DB cần đúng trạng thái để truy vấn/liệt kê.)
--  2. Education stats không nguồn: script riêng xử lý —
--     xem backend/src/database/migrations/cleanup_synthetic_education_stats.sql
--     (KHÔNG lặp lại ở đây để tránh nhân bản logic xoá).
--  3. Wifi "Chưa rõ" (is_free NULL): không đụng DB — frontend đã render
--     trạng thái "Chưa rõ" riêng, không suy diễn thành "Trả tiền".
--
-- Idempotent: chạy lại nhiều lần không lỗi, không đổi thêm dòng nào
-- (điều kiện WHERE chỉ khớp đúng các dòng còn ở trạng thái sai).

UPDATE events
SET status = 'ended',
    updated_at = NOW()
WHERE status = 'active'
  AND end_date < NOW();


-- --------------------------------------------------------------------------
-- DATA — xoá education_stats không nguồn
-- nguồn: cleanup_synthetic_education_stats.sql (16 dòng)
-- --------------------------------------------------------------------------

-- Xoá các dòng education_stats không có nguồn.
--
-- Bộ seed cũ (`scripts/seed_education.py` + `scripts/seed_analytics_data.py`)
-- sinh metric bằng `random.uniform(...)` và để trống cột `source`. Các dòng đó
-- khiến `/api/ai/forecast/gaps` và `/api/ai/analytics/trends` đưa ra "dự báo"
-- trông rất chắc chắn nhưng không có cơ sở.
--
-- Quy tắc từ nay: một dòng education_stats chỉ được dùng khi có `source`
-- (xem `ai-service/routers/analytics.py::_filter_sourced_stats`). Dòng không
-- nguồn bị bỏ qua, nên xoá luôn khỏi DB cho sạch.
--
-- Chạy một lần trên Supabase sau khi deploy:
--   psql "$DATABASE_URL" -f backend/src/database/migrations/cleanup_synthetic_education_stats.sql

DELETE FROM education_stats
WHERE source IS NULL OR btrim(source) = '';


-- --------------------------------------------------------------------------
-- SEED — học bổng
-- nguồn: seed_scholarships.sql (212 dòng)
-- --------------------------------------------------------------------------

-- =====================================================
-- EduMap Scholarships Seed Data
-- =====================================================

-- =====================================================
-- 1. SCHOLARSHIPS SAMPLE DATA
-- =====================================================

INSERT INTO scholarships (title, description, provider, location, value_amount, deadline, eligibility_criteria, apply_url) VALUES

-- Local Scholarships (Vietnam)
('Học bổng Tài năng DNTU', 
'Học bổng dành cho sinh viên có thành tích học tập xuất sắc tại Đại học Công nghệ Đồng Nai. Áp dụng cho tất cả các ngành đào tạo hệ chính quy.',
'Dại học Công nghệ Đồng Nai',
ST_SetSRID(ST_MakePoint(107.1825, 10.9567), 4326)::geography,
50000000,
'2026-09-30 23:59:59+07',
'{"min_gpa": 3.5, "year": [1, 2, 3, 4], "full_time": true, "no_disciplinary": true}',
'https://dntu.edu.vn/hoc-bong-tai-nang'
),

('Học bổng Khuyến khích Học tập',
'Học bổng khuyến khích dành cho sinh viên có kết quả học tập tốt và tham gia tích cực các hoạt động đoàn thể.',
'Bộ Giáo dục và Đào tạo',
ST_SetSRID(ST_MakePoint(107.1825, 10.9567), 4326)::geography,
20000000,
'2026-08-31 23:59:59+07',
'{"min_gpa": 3.0, "year": [1, 2, 3, 4], "full_time": true, "activity_participation": true}',
'https://moet.gov.vn/hoc-bong'
),

('Học bổng Đồng Nai cho Sinh viên khó khăn',
'Học bổng hỗ trợ sinh viên có hoàn cảnh khó khăn tại tỉnh Đồng Nai. Ưu tiên sinh viên dân tộc thiểu số và con gia đình chính sách.',
'Ủy ban nhân dân tỉnh Đồng Nai',
ST_SetSRID(ST_MakePoint(107.1825, 10.9567), 4326)::geography,
30000000,
'2026-10-15 23:59:59+07',
'{"min_gpa": 2.5, "year": [1, 2, 3, 4], "full_time": true, "economic_difficulty": true, "ethnic_minority": false}',
'https://dongnai.gov.vn/hoc-bong'
),

('Học bổng Nữ sinh Công nghệ',
'Học bổng dành riêng cho nữ sinh viên ngành Công nghệ Thông tin, Khoa học Máy tính và các ngành liên quan. Mục tiêu tăng tỷ lệ nữ trong ngành IT.',
'Hiệp hội CNTT Việt Nam',
ST_SetSRID(ST_MakePoint(107.1825, 10.9567), 4326)::geography,
25000000,
'2026-07-31 23:59:59+07',
'{"min_gpa": 3.0, "year": [1, 2, 3], "gender": "female", "fields": ["Computer Science", "Information Technology", "Software Engineering"]}',
'https://vinasa.org.vn/hoc-bong-nu-sinh'
),

('Học bổng Du học Nhật Bản JASSO',
'Học bổng dành cho sinh viên Việt Nam muốn du học tại Nhật Bản. Bao gồm học phí và chi phí sinh hoạt trong 1 năm đầu.',
'Japan Student Services Organization (JASSO)',
ST_SetSRID(ST_MakePoint(139.6917, 35.6895), 4326)::geography,
120000000,
'2026-04-30 23:59:59+07',
'{"min_gpa": 3.2, "year": [2, 3], "full_time": true, "japanese_level": "N3", "under_25": true}',
'https://www.jasso.go.jp/en/ryugaku奖学金/'
),

-- International Scholarships
('Fulbright Vietnamese Student Program',
'Chương trình học bổng Fulbright dành cho sinh viên Việt Nam muốn học thạc sĩ tại Hoa Kỳ. Bao gồm toàn bộ chi phí học tập và sinh hoạt.',
'U.S. Department of State',
ST_SetSRID(ST_MakePoint(-77.0369, 38.9072), 4326)::geography,
500000000,
'2026-05-15 23:59:59+07',
'{"min_gpa": 3.5, "experience": "2+ years", "english_level": "TOEFL 80+", "leadership": true, "community_service": true}',
'https://fulbrightvietnam.org/apply/'
),

('Chevening Scholarship',
'Học bổng của chính phủ Vương quốc Anh cho chương trình thạc sĩ tại các trường đại học Anh. Yêu cầu kinh nghiệm làm việc 2+ năm.',
'UK Government (FCDO)',
ST_SetSRID(ST_MakePoint(-0.1276, 51.5074), 4326)::geography,
450000000,
'2026-11-02 23:59:59+07',
'{"min_gpa": 3.0, "experience": "2+ years", "english_level": "IELTS 6.5+", "leadership": true, "return_to_home": true}',
'https://www.chevening.org/scholarships/'
),

('Australia Awards Scholarships',
'Học bổng của chính phủ Australia cho sinh viên từ các nước đang phát triển. Áp dụng cho chương trình thạc sĩ và nghiên cứu sinh.',
'Department of Foreign Affairs and Trade (DFAT)',
ST_SetSRID(ST_MakePoint(149.1300, -35.2809), 4326)::geography,
400000000,
'2026-04-30 23:59:59+07',
'{"min_gpa": 3.0, "experience": "2+ years", "english_level": "IELTS 6.5+", "development_impact": true, "return_to_home": true}',
'https://www.dfat.gov.au/people-to-people/australia-awards'
),

('Erasmus Mundus Joint Master Degree',
'Chương trình thạc sĩ chung của EU, sinh viên học tại 2-3 trường đại học ở châu Âu. Bao gồm học phí, chi phí sinh hoạt và bảo hiểm.',
'European Commission',
ST_SetSRID(ST_MakePoint(4.3517, 50.8503), 4326)::geography,
350000000,
'2026-01-15 23:59:59+07',
'{"min_gpa": 3.0, "year": [3, 4], "english_level": "IELTS 6.5+", "bachelor_degree": true, "under_35": true}',
'https://erasmus-plus.ec.europa.eu/scholarships'
),

('DAAD Scholarship for Development',
'Học bổng của DAAD (Đức) cho sinh viên từ các nước đang phát triển muốn học thạc sĩ tại Đức. Ưu tiên các ngành liên quan đến phát triển.',
'Deutscher Akademischer Austauschdienst (DAAD)',
ST_SetSRID(ST_MakePoint(13.4050, 52.5200), 4326)::geography,
300000000,
'2026-10-15 23:59:59+07',
'{"min_gpa": 3.0, "experience": "2+ years", "german_level": "B1", "development_focus": true, "under_36": true}',
'https://www.daad.de/en/study-and-research-in-germany/scholarships/'
),

-- STEM Scholarships
('Học bổng STEM Vietnam',
'Học bổng dành cho sinh viên ngành Khoa học, Công nghệ, Kỹ thuật và Toán học. Ưu tiên nghiên cứu và đổi mới sáng tạo.',
'Quỹ Hỗ trợ STEM Việt Nam',
ST_SetSRID(ST_MakePoint(107.1825, 10.9567), 4326)::geography,
40000000,
'2026-06-30 23:59:59+07',
'{"min_gpa": 3.3, "year": [2, 3, 4], "fields": ["STEM"], "research_interest": true, "innovation": true}',
'https://stemvietnam.org/hoc-bong'
),

('Google Generation Scholarship', 
'Học bổng của Google dành cho sinh viên từ các nhóm underrepresented trong ngành công nghệ. Ưu tiên nữ sinh, sinh viên da màu, và người khuyết tật.',
'Google',
ST_SetSRID(ST_MakePoint(-122.0841, 37.4220), 4326)::geography,
200000000,
'2026-12-01 23:59:59+07',
'{"min_gpa": 3.0, "year": [2, 3], "fields": ["Computer Science", "Engineering"], "underrepresented": true, "community_involvement": true}',
'https://buildyourfuture.withgoogle.com/scholarships'
),

('Microsoft Imagine Cup Scholarship',
'Học bổng dành cho sinh viên có dự án đổi mới sáng tạo sử dụng công nghệ Microsoft. Ưu tiên dự án giải quyết vấn đề xã hội.',
'Microsoft',
ST_SetSRID(ST_MakePoint(-122.1215, 47.6815), 4326)::geography,
150000000,
'2026-03-31 23:59:59+07',
'{"min_gpa": 3.0, "year": [2, 3, 4], "fields": ["Technology", "Engineering"], "innovation": true, "social_impact": true}',
'https://imaginecup.microsoft.com/'
),

('Samsung Innovation Campus Scholarship',
'Học bổng của Samsung dành cho sinh viên có thành tích xuất sắc trong lĩnh vực đổi mới sáng tạo và công nghệ.',
'Samsung Electronics',
ST_SetSRID(ST_MakePoint(126.9780, 37.5665), 4326)::geography,
100000000,
'2026-08-15 23:59:59+07',
'{"min_gpa": 3.2, "year": [2, 3], "fields": ["Technology", "Engineering", "Design"], "innovation": true}',
'https://www.samsung.com/global/innovation-campus/'
),

-- Research Scholarships
('Học bổng Nghiên cứu sinh博士',
'Học bổng dành cho nghiên cứu sinh tiến sĩ tại các trường đại học hàng đầu. Bao gồm toàn bộ chi phí nghiên cứu và sinh hoạt.',
'Bộ Giáo dục và Đào tạo',
ST_SetSRID(ST_MakePoint(107.1825, 10.9567), 4326)::geography,
200000000,
'2026-03-15 23:59:59+07',
'{"degree": "PhD", "min_gpa": 3.5, "research_proposal": true, "publications": "preferred", "under_35": true}',
'https://moet.gov.vn/tim-kiem?q=hoc+bong+ncs'
)

ON CONFLICT (title) DO NOTHING;

-- =====================================================
-- 2. SCHOLARSHIP CATEGORIES
-- =====================================================

CREATE TABLE IF NOT EXISTS scholarship_categories (
    id SERIAL PRIMARY KEY,
    name VARCHAR(255) NOT NULL,
    description TEXT,
    icon VARCHAR(255),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_scholarship_categories_name ON scholarship_categories(name);

INSERT INTO scholarship_categories (name, description, icon) VALUES
('Local', 'Học bổng trong nước', 'flag'),
('International', 'Học bổng quốc tế', 'globe'),
('STEM', 'Học bổng ngành Khoa học và Công nghệ', 'flask'),
('Research', 'Học bổng nghiên cứu', 'search'),
('Need-based', 'Học bổng dựa trên hoàn cảnh', 'heart'),
('Merit-based', 'Học bổng dựa trên thành tích', 'award'),
('Women', 'Học bổng dành cho nữ sinh', 'female'),
('Minority', 'Học bổng dành cho dân tộc thiểu số', 'users')

ON CONFLICT (name) DO NOTHING;

-- =====================================================
-- 3. SCHOLARSHIP APPLICATIONS SAMPLE
-- =====================================================

-- Note: This assumes demo users and scholarships exist
-- Uncomment and modify IDs as needed

-- INSERT INTO scholarship_applications (scholarship_id, user_id, status, documents, personal_statement) VALUES
-- ((SELECT id FROM scholarships WHERE title = 'Học bổng Tài năng DNTU' LIMIT 1),
--  'demo-user-uuid-1',
--  'pending',
--  '{"transcript": "path/to/transcript.pdf", "recommendation_letter": "path/to/letter.pdf"}',
--  'Em rất mong muốn nhận được học bổng này để tiếp tục phát triển bản thân...')
-- ON CONFLICT DO NOTHING;

-- =====================================================
-- SUMMARY
-- =====================================================
-- Total scholarships: 15 (4 local, 6 international, 3 STEM, 2 research)
-- Total categories: 8 categories
-- Each scholarship has detailed eligibility_criteria JSONB
-- =====================================================


-- --------------------------------------------------------------------------
-- SEED — lộ trình nghề nghiệp
-- nguồn: seed_career_paths.sql (705 dòng)
-- --------------------------------------------------------------------------

-- =====================================================
-- EduMap Career Paths Seed Data
-- =====================================================

-- =====================================================
-- 1. CAREER PATHS WITH DETAILED ROADMAPS
-- =====================================================

INSERT INTO career_paths (title, description, skills_required, roadmap_json, salary_range, demand_level, resources) VALUES

-- 1. AI Engineer
('AI Engineer', 'Chuyên gia phát triển hệ thống trí tuệ nhân tạo, machine learning và deep learning', 
'["Python", "TensorFlow", "PyTorch", "Machine Learning", "Deep Learning", "NLP", "Computer Vision", "MLOps", "Statistics", "Linear Algebra"]',
'{
  "steps": [
    {
      "id": 1,
      "title": "Nền tảng Toán học và Lập trình",
      "duration": "3-4 tháng",
      "description": "Xây dựng nền tảng vững chắc về toán học và lập trình Python",
      "skills": ["Python", "Linear Algebra", "Calculus", "Probability", "Statistics"],
      "resources": ["Coursera: Mathematics for Machine Learning", "Python for Data Science"],
      "milestone": "Hoàn thành 5 bài tập Python và 3 bài toán toán học"
    },
    {
      "id": 2,
      "title": "Machine Learning cơ bản",
      "duration": "2-3 tháng",
      "description": "Học các thuật toán ML cơ bản và cách áp dụng",
      "skills": ["Supervised Learning", "Unsupervised Learning", "Scikit-learn", "Pandas", "NumPy"],
      "resources": ["Andrew Ng: Machine Learning", "Hands-on ML with Scikit-Learn"],
      "milestone": "Xây dựng 3 dự án ML hoàn chỉnh"
    },
    {
      "id": 3,
      "title": "Deep Learning",
      "duration": "3-4 tháng",
      "description": "Học về neural networks và các kiến trúc deep learning",
      "skills": ["Neural Networks", "CNN", "RNN", "TensorFlow", "PyTorch", "Keras"],
      "resources": ["Deep Learning Specialization (Coursera)", "Fast.ai"],
      "milestone": "Xây dựng model nhận diện ảnh và xử lý ngôn ngữ"
    },
    {
      "id": 4,
      "title": "NLP và Computer Vision",
      "duration": "3-4 tháng",
      "description": "Chuyên sâu vào xử lý ngôn ngữ tự nhiên và thị giác máy tính",
      "skills": ["NLP", "Transformers", "BERT", "GPT", "Object Detection", "Image Segmentation"],
      "resources": ["Hugging Face Course", "Stanford CS231n"],
      "milestone": "Xây dựng chatbot AI và hệ thống nhận diện đối tượng"
    },
    {
      "id": 5,
      "title": "MLOps và Production",
      "duration": "2-3 tháng",
      "description": "Học cách deploy và vận hành ML models trong production",
      "skills": ["Docker", "Kubernetes", "MLflow", "Airflow", "AWS/GCP", "Model Monitoring"],
      "resources": ["MLOps Specialization", "Google Cloud ML Engineer"],
      "milestone": "Deploy 2 model lên production với monitoring"
    },
    {
      "id": 6,
      "title": "Dự án thực tế và Portfolio",
      "duration": "2-3 tháng",
      "description": "Xây dựng portfolio và dự án thực tế để apply việc làm",
      "skills": ["Problem Solving", "Communication", "Teamwork", "Portfolio Building"],
      "resources": ["Kaggle Competitions", "GitHub Projects"],
      "milestone": "Hoàn thành 2 dự án Kaggle và portfolio GitHub"
    }
  ],
  "total_duration": "15-21 tháng",
  "difficulty": "hard",
  "prerequisites": ["Kiến thức cơ bản về lập trình", "Đại số tuyến tính", "Xác suất thống kê"]
}',
'$1,500 - $5,000/tháng', 'very_high',
'["https://www.coursera.org/specializations/machine-learning-introduction", "https://www.fast.ai/", "https://www.educative.io/"]'
),

-- 2. Data Scientist
('Data Scientist', 'Chuyên gia phân tích dữ liệu, trích xuất insights và đưa ra quyết định kinh doanh dựa trên dữ liệu',
'["Python", "R", "SQL", "Pandas", "NumPy", "Scikit-learn", "Tableau", "Power BI", "Statistics", "A/B Testing"]',
'{
  "steps": [
    {
      "id": 1,
      "title": "Nền tảng Thống kê và SQL",
      "duration": "2-3 tháng",
      "description": "Học thống kê cơ bản và SQL cho phân tích dữ liệu",
      "skills": ["Statistics", "SQL", "Descriptive Analytics", "Hypothesis Testing"],
      "resources": ["Khan Academy Statistics", "SQL for Data Analysis"],
      "milestone": "Hoàn thành 5 bài phân tích SQL"
    },
    {
      "id": 2,
      "title": "Python cho Data Science",
      "duration": "2-3 tháng",
      "description": "Học Python và các thư viện phân tích dữ liệu",
      "skills": ["Python", "Pandas", "NumPy", "Matplotlib", "Seaborn"],
      "resources": ["Python for Data Analysis (Wes McKinney)", "DataCamp"],
      "milestone": "Xây dựng 3 dự án phân tích dữ liệu với Python"
    },
    {
      "id": 3,
      "title": "Machine Learning cho Data Science",
      "duration": "3-4 tháng",
      "description": "Áp dụng ML vào phân tích dữ liệu kinh doanh",
      "skills": ["Regression", "Classification", "Clustering", "Scikit-learn", "Feature Engineering"],
      "resources": ["Hands-on ML with Scikit-Learn", "Google ML Crash Course"],
      "milestone": "Xây dựng model dự đoán doanh thu và phân khúc khách hàng"
    },
    {
      "id": 4,
      "title": "Data Visualization và Reporting",
      "duration": "2 tháng",
      "description": "Học cách trực quan hóa và trình bày dữ liệu",
      "skills": ["Tableau", "Power BI", "Matplotlib", "Storytelling", "Dashboard Design"],
      "resources": ["Tableau Public", "Storytelling with Data"],
      "milestone": "Xây dựng 2 dashboard tương tác"
    },
    {
      "id": 5,
      "title": "A/B Testing và Experimentation",
      "duration": "1-2 tháng",
      "description": "Học cách thiết kế và phân tích experiments",
      "skills": ["A/B Testing", "Statistical Significance", "Experiment Design", "Causal Inference"],
      "resources": ["Udacity A/B Testing", "Trustworthy Online Controlled Experiments"],
      "milestone": "Thiết kế và phân tích 2 experiments"
    },
    {
      "id": 6,
      "title": "Dự án Portfolio và Interview Prep",
      "duration": "2-3 tháng",
      "description": "Xây dựng portfolio và chuẩn bị phỏng vấn",
      "skills": ["Portfolio Building", "Case Studies", "Communication", "Business Acumen"],
      "resources": ["Data Science Portfolio Projects", "Ace the Data Science Interview"],
      "milestone": "Hoàn thành 3 dự án portfolio và 5 case studies"
    }
  ],
  "total_duration": "12-17 tháng",
  "difficulty": "medium",
  "prerequisites": ["Kiến thức cơ bản về lập trình", "Thống kê cơ bản"]
}',
'$1,200 - $4,000/tháng', 'very_high',
'["https://www.coursera.org/specializations/data-science", "https://www.datacamp.com/", "https://www.tableau.com/learn"]'
),

-- 3. Full-stack Developer
('Full-stack Developer', 'Lveloper ứng dụng web hoàn chỉnh từ frontend đến backend',
'["JavaScript", "TypeScript", "React", "Next.js", "Node.js", "Express", "PostgreSQL", "MongoDB", "Docker", "Git"]',
'{
  "steps": [
    {
      "id": 1,
      "title": "Nền tảng Web Development",
      "duration": "2-3 tháng",
      "description": "Học HTML, CSS, JavaScript cơ bản",
      "skills": ["HTML5", "CSS3", "JavaScript ES6+", "Responsive Design", "Git"],
      "resources": ["freeCodeCamp", "The Odin Project", "MDN Web Docs"],
      "milestone": "Xây dựng 3 trang web responsive"
    },
    {
      "id": 2,
      "title": "Frontend Framework",
      "duration": "3-4 tháng",
      "description": "Học React và các framework hiện đại",
      "skills": ["React", "Next.js", "TypeScript", "Tailwind CSS", "State Management"],
      "resources": ["React Documentation", "Next.js Learn", "TypeScript Handbook"],
      "milestone": "Xây dựng ứng dụng React hoàn chỉnh"
    },
    {
      "id": 3,
      "title": "Backend Development",
      "duration": "3-4 tháng",
      "description": "Học Node.js và phát triển API",
      "skills": ["Node.js", "Express", "REST API", "Authentication", "Database Design"],
      "resources": ["Node.js Documentation", "Express.js Guide", "RESTful API Design"],
      "milestone": "Xây dựng REST API với authentication"
    },
    {
      "id": 4,
      "title": "Database và DevOps",
      "duration": "2-3 tháng",
      "description": "Học database và deployment",
      "skills": ["PostgreSQL", "MongoDB", "Docker", "CI/CD", "AWS/GCP Basics"],
      "resources": ["PostgreSQL Tutorial", "Docker Documentation", "AWS Free Tier"],
      "milestone": "Deploy ứng dụng với Docker và CI/CD"
    },
    {
      "id": 5,
      "title": "Dự án Full-stack",
      "duration": "3-4 tháng",
      "description": "Xây dựng dự án full-stack hoàn chỉnh",
      "skills": ["System Design", "Performance Optimization", "Security", "Testing"],
      "resources": ["Full Stack Open", "Build Real World Projects"],
      "milestone": "Xây dựng và deploy 2 dự án full-stack"
    },
    {
      "id": 6,
      "title": "Portfolio và Job Search",
      "duration": "1-2 tháng",
      "description": "Xây dựng portfolio và tìm việc",
      "skills": ["Portfolio Building", "Resume Writing", "Interview Prep", "Networking"],
      "resources": ["GitHub Portfolio Guide", "Tech Interview Handbook"],
      "milestone": "Portfolio GitHub 5+ projects và apply 10+ việc"
    }
  ],
  "total_duration": "14-20 tháng",
  "difficulty": "medium",
  "prerequisites": ["Kiến thức cơ bản về máy tính", "Logic tư duy"]
}',
'$800 - $3,500/tháng', 'high',
'["https://www.freecodecamp.org/", "https://nextjs.org/learn", "https://fullstackopen.com/"]'
),

-- 4. UI/UX Designer
('UI/UX Designer', 'Chuyên gia thiết kế giao diện và trải nghiệm người dùng cho ứng dụng và website',
'["Figma", "Adobe XD", "Sketch", "Prototyping", "User Research", "Wireframing", "Design Systems", "Typography", "Color Theory", "Accessibility"]',
'{
  "steps": [
    {
      "id": 1,
      "title": "Nền tảng Design",
      "duration": "2-3 tháng",
      "description": "Học các nguyên tắc thiết kế cơ bản",
      "skills": ["Design Principles", "Typography", "Color Theory", "Layout", "Visual Hierarchy"],
      "resources": ["Design Principles (Coursera)", "Refactoring UI"],
      "milestone": "Thiết kế 5 UI screens cơ bản"
    },
    {
      "id": 2,
      "title": "UI Design với Figma",
      "duration": "2-3 tháng",
      "description": "Thành thạo Figma cho UI design",
      "skills": ["Figma", "Auto Layout", "Components", "Design Systems", "Prototyping"],
      "resources": ["Figma Documentation", "Figma Academy"],
      "milestone": "Xây dựng design system hoàn chỉnh"
    },
    {
      "id": 3,
      "title": "UX Research",
      "duration": "2 tháng",
      "description": "Học cách nghiên cứu người dùng",
      "skills": ["User Research", "User Interviews", "Surveys", "Usability Testing", "Personas"],
      "resources": ["UX Research Guide", "Don Norman: Design of Everyday Things"],
      "milestone": "Thực hiện 3 usability tests"
    },
    {
      "id": 4,
      "title": "Interaction Design",
      "duration": "2-3 tháng",
      "description": "Thiết kế tương tác và micro-interactions",
      "skills": ["Interaction Design", "Micro-interactions", "Animation", "Prototyping", "User Flows"],
      "resources": ["Interaction Design Foundation", "Principle", "Framer"],
      "milestone": "Thiết kế 2 app với interaction details"
    },
    {
      "id": 5,
      "title": "Portfolio và Case Studies",
      "duration": "2-3 tháng",
      "description": "Xây dựng portfolio UX case studies",
      "skills": ["Case Study Writing", "Portfolio Design", "Presentation", "Storytelling"],
      "resources": ["UX Portfolio Formula", "Case Study Club"],
      "milestone": "Hoàn thành 3 case studies cho portfolio"
    }
  ],
  "total_duration": "10-14 tháng",
  "difficulty": "medium",
  "prerequisites": ["Sở thích về thiết kế", "Kỹ năng quan sát"]
}',
'$700 - $3,000/tháng', 'high',
'["https://www.figma.com/", "https://www.interaction-design.org/", "https://www.nngroup.com/"]'
),

-- 5. DevOps Engineer
('DevOps Engineer', 'Chuyên gia vận hành và tự động hóa quy trình phát triển phần mềm',
'["Linux", "Docker", "Kubernetes", "Jenkins", "GitHub Actions", "Terraform", "AWS/Azure/GCP", "Monitoring", "Security", "Scripting"]',
'{
  "steps": [
    {
      "id": 1,
      "title": "Nền tảng Linux và Networking",
      "duration": "2-3 tháng",
      "description": "Học Linux cơ bản và networking",
      "skills": ["Linux Commands", "Shell Scripting", "Networking", "TCP/IP", "DNS", "HTTP"],
      "resources": ["Linux Journey", "Linux Administration Course"],
      "milestone": "Thành thạo Linux command line và networking basics"
    },
    {
      "id": 2,
      "title": "Containerization với Docker",
      "duration": "2 tháng",
      "description": "Học Docker và container orchestration",
      "skills": ["Docker", "Docker Compose", "Dockerfile", "Container Security", "Image Optimization"],
      "resources": ["Docker Documentation", "Docker Deep Dive"],
      "milestone": "Containerize 3 ứng dụng khác nhau"
    },
    {
      "id": 3,
      "title": "Kubernetes",
      "duration": "3-4 tháng",
      "description": "Học Kubernetes cho production deployment",
      "skills": ["Kubernetes", "Pods", "Services", "Deployments", "Helm", "Kustomize"],
      "resources": ["Kubernetes Documentation", "Kubernetes in Action"],
      "milestone": "Deploy ứng dụng lên cluster Kubernetes"
    },
    {
      "id": 4,
      "title": "CI/CD và Automation",
      "duration": "2-3 tháng",
      "description": "Học CI/CD pipelines và automation",
      "skills": ["Jenkins", "GitHub Actions", "GitLab CI", "Pipeline Design", "Testing Automation"],
      "resources": ["Jenkins Documentation", "GitHub Actions Course"],
      "milestone": "Xây dựng CI/CD pipeline hoàn chỉnh"
    },
    {
      "id": 5,
      "title": "Cloud và Infrastructure as Code",
      "duration": "3-4 tháng",
      "description": "Học cloud computing và IaC",
      "skills": ["AWS/Azure/GCP", "Terraform", "Ansible", "Infrastructure Design", "Cost Optimization"],
      "resources": ["AWS Free Tier", "Terraform Documentation"],
      "milestone": "Deploy infrastructure với Terraform trên AWS"
    },
    {
      "id": 6,
      "title": "Monitoring và Security",
      "duration": "2 tháng",
      "description": "Học monitoring và security cho DevOps",
      "skills": ["Prometheus", "Grafana", "ELK Stack", "Security Best Practices", "Compliance"],
      "resources": ["Prometheus Documentation", "DevSecOps Guide"],
      "milestone": "Setup monitoring stack và security audit"
    }
  ],
  "total_duration": "14-18 tháng",
  "difficulty": "hard",
  "prerequisites": ["Kiến thức cơ bản về lập trình", "Hiểu biết về web servers"]
}',
'$1,200 - $4,500/tháng', 'very_high',
'["https://www.docker.com/", "https://kubernetes.io/docs/home/", "https://www.terraform.io/docs"]'
),

-- 6. Cybersecurity Analyst
('Cybersecurity Analyst', 'Chuyên gia bảo mật thông tin, phát hiện và ngăn chặn mối đe dọa mạng',
'["Network Security", "Cryptography", "Penetration Testing", "SIEM", "Firewalls", "Incident Response", "Linux", "Python", "SQL", "Compliance"]',
'{
  "steps": [
    {
      "id": 1,
      "title": "Nền tảng An ninh mạng",
      "duration": "2-3 tháng",
      "description": "Học các khái niệm cơ bản về bảo mật",
      "skills": ["Security Fundamentals", "CIA Triad", "Risk Assessment", "Compliance"],
      "resources": ["CompTIA Security+", "Cybrary"],
      "milestone": "Hoàn thành chứng chỉ Security+ basics"
    },
    {
      "id": 2,
      "title": "Networking và Security",
      "duration": "2-3 tháng",
      "description": "Học networking và security protocols",
      "skills": ["TCP/IP", "Firewalls", "VPNs", "IDS/IPS", "Network Security"],
      "resources": ["Network Security Course", "Wireshark Tutorial"],
      "milestone": "Configure firewall và analyze network traffic"
    },
    {
      "id": 3,
      "title": "Operating System Security",
      "duration": "2 tháng",
      "description": "Học bảo mật hệ điều hành",
      "skills": ["Linux Security", "Windows Security", "Hardening", "Access Control"],
      "resources": ["Linux Security Course", "Windows Security Baselines"],
      "milestone": "Harden 2 hệ điều hành khác nhau"
    },
    {
      "id": 4,
      "title": "Penetration Testing",
      "duration": "3-4 tháng",
      "description": "Học ethical hacking và penetration testing",
      "skills": ["Penetration Testing", "Vulnerability Assessment", "Metasploit", "Burp Suite", "OWASP Top 10"],
      "resources": ["PTES", "OWASP Testing Guide", "Hack The Box"],
      "milestone": "Hoàn thành 5 bài penetration testing"
    },
    {
      "id": 5,
      "title": "Security Operations",
      "duration": "2-3 tháng",
      "description": "Học vận hành bảo mật và incident response",
      "skills": ["SIEM", "Splunk", "Incident Response", "Threat Hunting", "Digital Forensics"],
      "resources": ["Splunk Documentation", "SANS Incident Response"],
      "milestone": "Setup SIEM và xử lý 3 incident scenarios"
    },
    {
      "id": 6,
      "title": "Certifications và Career",
      "duration": "2-3 tháng",
      "description": "Chuẩn bị chứng chỉ vàapply việc",
      "skills": ["CEH", "OSCP", "CISSP", "Resume Building", "Interview Prep"],
      "resources": ["EC-Council CEH", "Offensive Security OSCP"],
      "milestone": "Đạt CEH hoặc OSCP certification"
    }
  ],
  "total_duration": "13-18 tháng",
  "difficulty": "hard",
  "prerequisites": ["Kiến thức cơ bản về networking", "LINUX basics"]
}',
'$1,000 - $4,000/tháng', 'high',
'["https://www.cybrary.com/", "https://www.hackthebox.com/", "https://owasp.org/"]'
),

-- 7. Mobile App Developer
('Mobile App Developer', 'Phát triển ứng dụng di động cho iOS và Android',
'["React Native", "Flutter", "Swift", "Kotlin", "Firebase", "REST API", "State Management", "Testing", "App Store Optimization", "UI/UX"]',
'{
  "steps": [
    {
      "id": 1,
      "title": "Nền tảng Mobile Development",
      "duration": "2-3 tháng",
      "description": "Học các khái niệm cơ bản về mobile development",
      "skills": ["Mobile Fundamentals", "UI/UX Principles", "Responsive Design", "App Architecture"],
      "resources": ["Google Android Course", "Apple iOS Course"],
      "milestone": "Xây dựng 2 app đơn giản (1 iOS, 1 Android)"
    },
    {
      "id": 2,
      "title": "Cross-platform với React Native",
      "duration": "3-4 tháng",
      "description": "Học React Native cho cross-platform development",
      "skills": ["React Native", "JavaScript", "TypeScript", "Navigation", "State Management"],
      "resources": ["React Native Documentation", "Expo Documentation"],
      "milestone": "Xây dựng app React Native hoàn chỉnh"
    },
    {
      "id": 3,
      "title": "Backend Integration",
      "duration": "2-3 tháng",
      "description": "Học cách tích hợp backend và APIs",
      "skills": ["REST API", "Firebase", "Authentication", "Real-time Data", "Push Notifications"],
      "resources": ["Firebase Documentation", "REST API Design"],
      "milestone": "Tích hợp app với backend và authentication"
    },
    {
      "id": 4,
      "title": "Advanced Features",
      "duration": "2-3 tháng",
      "description": "Học các tính năng nâng cao",
      "skills": ["Offline Support", "Performance Optimization", "Analytics", "Testing", "CI/CD"],
      "resources": ["Mobile Performance Guide", "App Testing Course"],
      "milestone": "Optimize performance và setup CI/CD"
    },
    {
      "id": 5,
      "title": "App Store và Portfolio",
      "duration": "2 tháng",
      "description": "Publish app lên store và xây dựng portfolio",
      "skills": ["App Store Optimization", "ASO", "Marketing", "Portfolio Building"],
      "resources": ["ASO Guide", "App Marketing Course"],
      "milestone": "Publish 1 app lên App Store và Google Play"
    }
  ],
  "total_duration": "11-15 tháng",
  "difficulty": "medium",
  "prerequisites": ["JavaScript basics", "HTML/CSS"]
}',
'$800 - $3,500/tháng', 'high',
'["https://reactnative.dev/", "https://flutter.dev/", "https://firebase.google.com/"]'
),

-- 8. Cloud Architect
('Cloud Architect', 'Chuyên gia thiết kế và triển khai giải pháp cloud computing',
'["AWS", "Azure", "GCP", "Terraform", "Kubernetes", "Microservices", "Security", "Cost Optimization", "Networking", "Serverless"]',
'{
  "steps": [
    {
      "id": 1,
      "title": "Nền tảng Cloud",
      "duration": "2-3 tháng",
      "description": "Học các khái niệm cơ bản về cloud computing",
      "skills": ["Cloud Fundamentals", "IaaS", "PaaS", "SaaS", "Cloud Models"],
      "resources": ["AWS Cloud Practitioner", "Azure Fundamentals", "GCP Associate"],
      "milestone": "Đạt chứng chỉ Cloud Practitioner"
    },
    {
      "id": 2,
      "title": "AWS Core Services",
      "duration": "3-4 tháng",
      "description": "Học các dịch vụ cốt lõi của AWS",
      "skills": ["EC2", "S3", "RDS", "Lambda", "VPC", "IAM", "CloudFormation"],
      "resources": ["AWS Documentation", "AWS Well-Architected Framework"],
      "milestone": "Deploy ứng dụng trên AWS với 5+ services"
    },
    {
      "id": 3,
      "title": "Infrastructure as Code",
      "duration": "2-3 tháng",
      "description": "Học Terraform và automation",
      "skills": ["Terraform", "Ansible", "CloudFormation", "ARM Templates", "Infrastructure Design"],
      "resources": ["Terraform Documentation", "HashiCorp Learn"],
      "milestone": "Xây dựng infrastructure với Terraform"
    },
    {
      "id": 4,
      "title": "Container Orchestration",
      "duration": "2-3 tháng",
      "description": "Học Kubernetes trên cloud",
      "skills": ["Kubernetes", "EKS", "AKS", "GKE", "Service Mesh", "Monitoring"],
      "resources": ["Kubernetes Documentation", "Cloud Kubernetes Services"],
      "milestone": "Deploy Kubernetes cluster trên AWS EKS"
    },
    {
      "id": 5,
      "title": "Architecture Design",
      "duration": "3-4 tháng",
      "description": "Học thiết kế kiến trúc cloud",
      "skills": ["System Design", "High Availability", "Disaster Recovery", "Cost Optimization", "Security"],
      "resources": ["AWS Well-Architected Framework", "Cloud Architecture Patterns"],
      "milestone": "Thiết kế kiến trúc cho 2 case studies"
    },
    {
      "id": 6,
      "title": "Certifications và Career",
      "duration": "2-3 tháng",
      "description": "Chuẩn bị chứng chỉ và apply việc",
      "skills": ["AWS Solutions Architect", "Azure Architect", "GCP Architect", "Interview Prep"],
      "resources": ["AWS SA Associate", "Azure Architect Expert"],
      "milestone": "Đạt AWS Solutions Architect Associate"
    }
  ],
  "total_duration": "14-20 tháng",
  "difficulty": "hard",
  "prerequisites": ["Linux basics", "Networking", "Web development basics"]
}',
'$1,500 - $5,500/tháng', 'very_high',
'["https://aws.amazon.com/training/", "https://azure.microsoft.com/en-us/training/", "https://cloud.google.com/training"]'
),

-- 9. Product Manager
('Product Manager', 'Quản lý sản phẩm phần mềm từ ý tưởng đến ra mắt thị trường',
'["Product Strategy", "User Research", "Agile/Scrum", "Data Analysis", "Roadmapping", "Stakeholder Management", "SQL", "Analytics", "Communication", "Leadership"]',
'{
  "steps": [
    {
      "id": 1,
      "title": "Nền tảng Product Management",
      "duration": "2 tháng",
      "description": "Học các khái niệm cơ bản về PM",
      "skills": ["Product Fundamentals", "Product Lifecycle", "Market Research", "Competitive Analysis"],
      "resources": ["Product School", "Inspired by Marty Cagan"],
      "milestone": "Phân tích 3 sản phẩm cạnh tranh"
    },
    {
      "id": 2,
      "title": "User Research và Discovery",
      "duration": "2-3 tháng",
      "description": "Học cách nghiên cứu người dùng",
      "skills": ["User Interviews", "Surveys", "Usability Testing", "Personas", "Journey Mapping"],
      "resources": ["UX Research Guide", "Lean Product Playbook"],
      "milestone": "Thực hiện 5 user interviews và tạo personas"
    },
    {
      "id": 3,
      "title": "Agile và Scrum",
      "duration": "1-2 tháng",
      "description": "Học Agile/Scrum methodology",
      "skills": ["Scrum", "Kanban", "Sprint Planning", "Backlog Management", "Retrospectives"],
      "resources": ["Scrum Guide", "Agile Alliance"],
      "milestone": "Leading 2 sprints với team"
    },
    {
      "id": 4,
      "title": "Data-Driven Product Decisions",
      "duration": "2-3 tháng",
      "description": "Học cách đưa ra quyết định dựa trên dữ liệu",
      "skills": ["SQL", "Analytics", "A/B Testing", "Metrics", "KPIs", "Data Visualization"],
      "resources": ["SQL for Product Managers", "Product Analytics Course"],
      "milestone": "Phân tích dữ liệu và đưa ra 3 product recommendations"
    },
    {
      "id": 5,
      "title": "Product Strategy và Roadmapping",
      "duration": "2-3 tháng",
      "description": "Học xây dựng chiến lược và roadmap sản phẩm",
      "skills": ["Product Strategy", "Roadmapping", "Prioritization", "Stakeholder Management"],
      "resources": ["Product Strategy Course", "Roadmapping Tools"],
      "milestone": "Xây dựng product roadmap cho 1 sản phẩm"
    },
    {
      "id": 6,
      "title": "Portfolio và Career",
      "duration": "2 tháng",
      "description": "Xây dựng portfolio và apply việc PM",
      "skills": ["Portfolio Building", "Case Studies", "Interview Prep", "Networking"],
      "resources": ["PM Interview Handbook", "Case Study Practice"],
      "milestone": "Hoàn thành 3 PM case studies"
    }
  ],
  "total_duration": "11-15 tháng",
  "difficulty": "medium",
  "prerequisites": ["Kinh nghiệm làm việc", "Kỹ năng giao tiếp"]
}',
'$1,200 - $4,500/tháng', 'high',
'["https://www.productschool.com/", "https://www.svpg.com/", "https://www.mindtheproduct.com/"]'
),

-- 10. Blockchain Developer
('Blockchain Developer', 'Phát triển ứng dụng phi tập trung (dApps) và smart contracts',
'["Solidity", "Ethereum", "Web3.js", "Hardhat", "Smart Contracts", "DeFi", "NFT", "IPFS", "React", "Node.js"]',
'{
  "steps": [
    {
      "id": 1,
      "title": "Nền tảng Blockchain",
      "duration": "2 tháng",
      "description": "Học các khái niệm cơ bản về blockchain",
      "skills": ["Blockchain Fundamentals", "Cryptography", "Consensus Mechanisms", "Bitcoin", "Ethereum"],
      "resources": ["Blockchain Basics (Coursera)", "Ethereum Whitepaper"],
      "milestone": "Hiểu rõ cách blockchain hoạt động"
    },
    {
      "id": 2,
      "title": "Smart Contracts với Solidity",
      "duration": "3-4 tháng",
      "description": "Học phát triển smart contracts trên Ethereum",
      "skills": ["Solidity", "Smart Contracts", "Hardhat", "Testing", "Security"],
      "resources": ["CryptoZombies", "Solidity Documentation"],
      "milestone": "Xây dựng 3 smart contracts hoàn chỉnh"
    },
    {
      "id": 3,
      "title": "DApp Development",
      "duration": "3-4 tháng",
      "description": "Học phát triển ứng dụng phi tập trung",
      "skills": ["Web3.js", "Ethers.js", "React", "IPFS", "MetaMask", "Wallet Integration"],
      "resources": ["DApp University", "Alchemy University"],
      "milestone": "Xây dựng DApp hoàn chỉnh với wallet integration"
    },
    {
      "id": 4,
      "title": "DeFi và NFT",
      "duration": "2-3 tháng",
      "description": "Học về DeFi protocols và NFTs",
      "skills": ["DeFi", "AMM", "Lending", "NFT", "ERC-721", "ERC-1155"],
      "resources": ["DeFi Academy", "NFT Development Course"],
      "milestone": "Xây dựng NFT marketplace hoặc DeFi protocol"
    },
    {
      "id": 5,
      "title": "Security và Auditing",
      "duration": "2 tháng",
      "description": "Học bảo mật smart contracts",
      "skills": ["Smart Contract Security", "Auditing", "Common Vulnerabilities", "Best Practices"],
      "resources": ["Smart Contract Best Practices", "Audit Course"],
      "milestone": "Audit 2 smart contracts và fix vulnerabilities"
    },
    {
      "id": 6,
      "title": "Portfolio và Career",
      "duration": "2 tháng",
      "description": "Xây dựng portfolio vàapply việc",
      "skills": ["Portfolio Building", "Open Source", "Networking", "Interview Prep"],
      "resources": ["Web3 Career Guide", "Blockchain Jobs"],
      "milestone": "Deploy 2 DApps lên mainnet và build portfolio"
    }
  ],
  "total_duration": "14-18 tháng",
  "difficulty": "hard",
  "prerequisites": ["JavaScript basics", "Web development", "Basic cryptography"]
}',
'$1,500 - $6,000/tháng', 'medium',
'["https://cryptozombies.io/", "https://www.alchemy.com/university", "https://ethereum.org/en/developers/"]'
)

ON CONFLICT (title) DO NOTHING;

-- =====================================================
-- 2. CAREER PATH CATEGORIES
-- =====================================================

-- Create career categories if not exists
CREATE TABLE IF NOT EXISTS career_categories (
    id SERIAL PRIMARY KEY,
    name VARCHAR(255) NOT NULL,
    description TEXT,
    icon VARCHAR(255),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_career_categories_name ON career_categories(name);

INSERT INTO career_categories (name, description, icon) VALUES
('Technology', 'Các nghề trong lĩnh vực công nghệ thông tin', 'code'),
('Design', 'Các nghề trong lĩnh vực thiết kế', 'palette'),
('Business', 'Các nghề trong lĩnh vực kinh doanh', 'briefcase'),
('Data', 'Các nghề trong lĩnh vực dữ liệu', 'database'),
('Security', 'Các nghề trong lĩnh vực bảo mật', 'shield'),
('Cloud', 'Các nghề trong lĩnh vực cloud computing', 'cloud')

ON CONFLICT (name) DO NOTHING;

-- =====================================================
-- SUMMARY
-- =====================================================
-- Total career paths: 10
-- Each path has 6 steps with detailed roadmap_json
-- Total resources: 30+ learning resources
-- Career categories: 6 categories
-- =====================================================


-- --------------------------------------------------------------------------
-- SEED — huy hiệu / điểm
-- nguồn: seed_gamification.sql (371 dòng)
-- --------------------------------------------------------------------------

-- =====================================================
-- EduMap Gamification Seed Data
-- =====================================================

-- =====================================================
-- 1. BADGES SEED DATA
-- =====================================================

-- Common Badges (5 badges)
INSERT INTO badges (name, description, icon_url, category, points_criteria, rarity) VALUES
('First Steps', 'Complete your profile and join EduMap', '/badges/first-steps.svg', 'onboarding', 100, 'common'),
('Explorer', 'Visit 10 different pages on EduMap', '/badges/explorer.svg', 'engagement', 200, 'common'),
('First Post', 'Create your first post in the community', '/badges/first-post.svg', 'community', 150, 'common'),
('Bookworm', 'Read your first learning material from the library', '/badges/bookworm.svg', 'learning', 150, 'common'),
('Map Pioneer', 'Add your first location to the educational map', '/badges/map-pioneer.svg', 'share', 200, 'common')
ON CONFLICT (name) DO NOTHING;

-- Rare Badges (5 badges)
INSERT INTO badges (name, description, icon_url, category, points_criteria, rarity) VALUES
('Community Star', 'Get 50 likes on your posts combined', '/badges/community-star.svg', 'community', 500, 'rare'),
('Mentor Match', 'Book your first mentoring session', '/badges/mentor-match.svg', 'mentorship', 400, 'rare'),
('Career Explorer', 'Complete 5 career quizzes', '/badges/career-explorer.svg', 'career', 600, 'rare'),
('Scholar Hunter', 'Apply for 3 scholarships', '/badges/scholar-hunter.svg', 'scholarship', 500, 'rare'),
('Event Enthusiast', 'Attend 5 different events', '/badges/event-enthusiast.svg', 'events', 500, 'rare')
ON CONFLICT (name) DO NOTHING;

-- Epic Badges (5 badges)
INSERT INTO badges (name, description, icon_url, category, points_criteria, rarity) VALUES
('Green Warrior', 'Complete 10 green challenges', '/badges/green-warrior.svg', 'green', 1000, 'epic'),
('Knowledge Sharer', 'Share 20 learning materials', '/badges/knowledge-sharer.svg', 'learning', 1200, 'epic'),
('Community Leader', 'Create 5 study groups and get 100 members total', '/badges/community-leader.svg', 'community', 1500, 'epic'),
('Internship Champion', 'Apply for 10 internships and get 3 offers', '/badges/internship-champion.svg', 'career', 1800, 'epic'),
('Hackathon Hero', 'Win 2 hackathon competitions', '/badges/hackathon-hero.svg', 'hackathon', 2000, 'epic')
ON CONFLICT (name) DO NOTHING;

-- Legendary Badges (5 badges)
INSERT INTO badges (name, description, icon_url, category, points_criteria, rarity) VALUES
('EduMap Legend', 'Reach level 50 and earn 10,000 points', '/badges/edumap-legend.svg', 'milestone', 10000, 'legendary'),
('Master Mentor', 'Conduct 100 mentoring sessions with 4.5+ average rating', '/badges/master-mentor.svg', 'mentorship', 8000, 'legendary'),
('Global Scholar', 'Study abroad and share your experience with 50+ students', '/badges/global-scholar.svg', 'international', 9000, 'legendary'),
('Innovation Pioneer', 'Win 5 hackathons and launch 3 startup projects', '/badges/innovation-pioneer.svg', 'innovation', 12000, 'legendary'),
('EduMap Founding Father', 'Be among the first 100 users and contribute to platform development', '/badges/founding-father.svg', 'special', 15000, 'legendary')
ON CONFLICT (name) DO NOTHING;

-- =====================================================
-- 2. USER POINTS ACTIONS TEMPLATES
-- =====================================================

-- Create a reference table for point actions (optional, for documentation)
CREATE TABLE IF NOT EXISTS point_actions (
    id SERIAL PRIMARY KEY,
    action_name VARCHAR(100) UNIQUE NOT NULL,
    description TEXT,
    points INTEGER NOT NULL,
    category VARCHAR(100),
    daily_limit INTEGER DEFAULT 0, -- 0 = unlimited
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Insert point actions
INSERT INTO point_actions (action_name, description, points, category, daily_limit) VALUES
-- Engagement Actions
('login', 'Daily login', 10, 'engagement', 1),
('complete_profile', 'Complete your user profile', 100, 'onboarding', 0),
('upload_avatar', 'Upload a profile picture', 50, 'onboarding', 0),
('verify_email', 'Verify your email address', 100, 'onboarding', 0),

-- Community Actions
('create_post', 'Create a new post in community', 20, 'community', 5),
('like_post', 'Like a post', 5, 'community', 20),
('comment_post', 'Comment on a post', 10, 'community', 10),
('share_post', 'Share a post', 15, 'community', 10),
('create_group', 'Create a study group', 100, 'community', 0),
('join_group', 'Join a study group', 30, 'community', 10),

-- Learning Actions
('view_material', 'View a learning material', 5, 'learning', 50),
('download_material', 'Download a learning material', 10, 'learning', 20),
('rate_material', 'Rate a learning material', 15, 'learning', 10),
('complete_material', 'Complete a learning material', 50, 'learning', 10),

-- Career Actions
('complete_career_quiz', 'Complete a career quiz', 30, 'career', 3),
('update_career_profile', 'Update your career profile', 20, 'career', 1),
('apply_job', 'Apply for a job', 25, 'career', 5),
('apply_internship', 'Apply for an internship', 25, 'career', 5),

-- Map Actions
('add_location', 'Add a new location to the map', 50, 'map', 5),
('review_location', 'Review a location on the map', 20, 'map', 10),
('report_wifi', 'Report a free WiFi spot', 30, 'map', 5),

-- Scholarship Actions
('apply_scholarship', 'Apply for a scholarship', 30, 'scholarship', 5),
('check_eligibility', 'Check scholarship eligibility', 10, 'scholarship', 10),

-- Mentor Actions
('book_mentor', 'Book a mentoring session', 40, 'mentorship', 3),
('complete_mentoring', 'Complete a mentoring session', 60, 'mentorship', 3),
('rate_mentor', 'Rate a mentor', 15, 'mentorship', 5),

-- Event Actions
('register_event', 'Register for an event', 20, 'events', 5),
('attend_event', 'Attend an event', 50, 'events', 3),
('organize_event', 'Organize an event', 100, 'events', 0),

-- Green Actions
('complete_green_challenge', 'Complete a green challenge', 100, 'green', 1),
('submit_green_activity', 'Submit a green activity', 50, 'green', 3),
('report_carbon_saved', 'Report carbon savings', 30, 'green', 5),

-- Volunteer Actions
('log_volunteer_hours', 'Log volunteer hours', 50, 'volunteer', 1),
('complete_volunteer_activity', 'Complete a volunteer activity', 100, 'volunteer', 1),

-- Hackathon Actions
('register_hackathon', 'Register for a hackathon', 30, 'hackathon', 0),
('submit_project', 'Submit a hackathon project', 50, 'hackathon', 1),
('win_hackathon', 'Win a hackathon', 500, 'hackathon', 0),

-- Donation Actions
('make_donation', 'Make a donation', 100, 'donation', 0),
('create_campaign', 'Create a donation campaign', 150, 'donation', 0),

-- Share Actions
('share_item', 'Share an item for borrowing', 30, 'share', 5),
('borrow_item', 'Borrow an item', 20, 'share', 5),

-- Certificate Actions
('earn_certificate', 'Earn a certificate', 100, 'certificate', 0),
('verify_certificate', 'Verify a certificate', 20, 'certificate', 10),

-- Survey Actions
('complete_survey', 'Complete a survey', 30, 'survey', 3),

-- AI Actions
('use_ai_chat', 'Use AI chatbot', 5, 'ai', 20),
('get_ai_recommendation', 'Get AI recommendation', 10, 'ai', 10),

-- Special Actions
('referral_signup', 'Refer a friend who signs up', 200, 'special', 0),
('streak_7_days', 'Login 7 days in a row', 100, 'streak', 0),
('streak_30_days', 'Login 30 days in a row', 500, 'streak', 0),
('first_action', 'Perform your first action on EduMap', 50, 'onboarding', 0)

ON CONFLICT (action_name) DO NOTHING;

-- =====================================================
-- 3. LEVEL THRESHOLDS
-- =====================================================

CREATE TABLE IF NOT EXISTS level_thresholds (
    level INTEGER PRIMARY KEY,
    min_points INTEGER NOT NULL,
    max_points INTEGER NOT NULL,
    title VARCHAR(100),
    badge_url TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Insert level thresholds (1-100)
INSERT INTO level_thresholds (level, min_points, max_points, title) VALUES
(1, 0, 100, 'Newcomer'),
(2, 101, 250, 'Beginner'),
(3, 251, 500, 'Learner'),
(4, 501, 800, 'Explorer'),
(5, 801, 1200, 'Adventurer'),
(6, 1201, 1700, 'Pioneer'),
(7, 1701, 2300, 'Pathfinder'),
(8, 2301, 3000, 'Navigator'),
(9, 3001, 3800, 'Voyager'),
(10, 3801, 4700, 'Traveler'),
(11, 4701, 5700, 'Journeyer'),
(12, 5701, 6800, 'Wayfarer'),
(13, 6801, 8000, 'Trekker'),
(14, 8001, 9300, 'Hiker'),
(15, 9301, 10700, 'Climber'),
(16, 10701, 12200, 'Mountaineer'),
(17, 12201, 13800, 'Summiteer'),
(18, 13801, 15500, 'Alpinist'),
(19, 15501, 17300, 'Conqueror'),
(20, 17301, 19200, 'Champion'),
(21, 19201, 21200, 'Hero'),
(22, 21201, 23300, 'Legend'),
(23, 23301, 25500, 'Mythic'),
(24, 25501, 27800, 'Epic'),
(25, 27801, 30200, 'Legendary'),
(26, 30201, 32700, 'Mythical'),
(27, 32701, 35300, 'Divine'),
(28, 35301, 38000, 'Celestial'),
(29, 38001, 40800, 'Transcendent'),
(30, 40801, 43700, 'Ascended'),
(31, 43701, 46700, 'Enlightened'),
(32, 46701, 49800, 'Illuminated'),
(33, 49801, 53000, 'Radiant'),
(34, 53001, 56300, 'Luminous'),
(35, 56301, 59700, 'Brilliant'),
(36, 59701, 63200, 'Dazzling'),
(37, 63201, 66800, 'Blazing'),
(38, 66801, 70500, 'Inferno'),
(39, 70501, 74300, 'Supernova'),
(40, 74301, 78200, 'Celestial Nova'),
(41, 78201, 82200, 'Stellar'),
(42, 82201, 86300, 'Galactic'),
(43, 86301, 90500, 'Universal'),
(44, 90501, 94800, 'Cosmic'),
(45, 94801, 99200, 'Infinite'),
(46, 99201, 103700, 'Eternal'),
(47, 103701, 108300, 'Immortal'),
(48, 108301, 113000, 'Divine Immortal'),
(49, 113001, 117800, 'Supreme'),
(50, 117801, 122700, 'EduMap Legend'),
(51, 122701, 127700, 'Transcendent Legend'),
(52, 127701, 132800, 'Mythic Legend'),
(53, 132801, 138000, 'Epic Legend'),
(54, 138001, 143300, 'Legendary Legend'),
(55, 143301, 148700, 'Divine Legend'),
(56, 148701, 154200, 'Celestial Legend'),
(57, 154201, 159800, 'Stellar Legend'),
(58, 159801, 165500, 'Galactic Legend'),
(59, 165501, 171300, 'Universal Legend'),
(60, 171301, 177200, 'Cosmic Legend'),
(61, 177201, 183200, 'Infinite Legend'),
(62, 183201, 189300, 'Eternal Legend'),
(63, 189301, 195500, 'Immortal Legend'),
(64, 195501, 201800, 'Supreme Legend'),
(65, 201801, 208200, 'Ultimate Legend'),
(66, 208201, 214700, 'Mythic Ultimate'),
(67, 214701, 221300, 'Epic Ultimate'),
(68, 221301, 228000, 'Legendary Ultimate'),
(69, 228001, 234800, 'Divine Ultimate'),
(70, 234801, 241700, 'Celestial Ultimate'),
(71, 241701, 248700, 'Stellar Ultimate'),
(72, 248701, 255800, 'Galactic Ultimate'),
(73, 255801, 263000, 'Universal Ultimate'),
(74, 263001, 270300, 'Cosmic Ultimate'),
(75, 270301, 277700, 'Infinite Ultimate'),
(76, 277701, 285200, 'Eternal Ultimate'),
(77, 285201, 292800, 'Immortal Ultimate'),
(78, 292801, 300500, 'Supreme Ultimate'),
(79, 300501, 308300, 'Ultimate Supreme'),
(80, 308301, 316200, 'Mythic Supreme'),
(81, 316201, 324200, 'Epic Supreme'),
(82, 324201, 332300, 'Legendary Supreme'),
(83, 332301, 340500, 'Divine Supreme'),
(84, 340501, 348800, 'Celestial Supreme'),
(85, 348801, 357200, 'Stellar Supreme'),
(86, 357201, 365700, 'Galactic Supreme'),
(87, 365701, 374300, 'Universal Supreme'),
(88, 374301, 383000, 'Cosmic Supreme'),
(89, 383001, 391800, 'Infinite Supreme'),
(90, 391801, 400700, 'Eternal Supreme'),
(91, 400701, 409700, 'Immortal Supreme'),
(92, 409701, 418800, 'Supreme Supreme'),
(93, 418801, 428000, 'Ultimate Supreme Supreme'),
(94, 428001, 437300, 'Mythic Ultimate Supreme'),
(95, 437301, 446700, 'Epic Ultimate Supreme'),
(96, 446701, 456200, 'Legendary Ultimate Supreme'),
(97, 456201, 465800, 'Divine Ultimate Supreme'),
(98, 465801, 475500, 'Celestial Ultimate Supreme'),
(99, 475501, 485300, 'Stellar Ultimate Supreme'),
(100, 485301, 999999999, 'EduMap Immortal')

ON CONFLICT (level) DO NOTHING;

-- =====================================================
-- 4. SAMPLE USER BADGES (for demo users)
-- =====================================================

-- Note: This assumes demo users exist in the users table
-- Uncomment and modify user IDs as needed

-- INSERT INTO user_badges (user_id, badge_id) VALUES
-- ('demo-user-uuid-1', (SELECT id FROM badges WHERE name = 'First Steps')),
-- ('demo-user-uuid-1', (SELECT id FROM badges WHERE name = 'Explorer')),
-- ('demo-user-uuid-1', (SELECT id FROM badges WHERE name = 'First Post'))
-- ON CONFLICT (user_id, badge_id) DO NOTHING;

-- =====================================================
-- 5. SAMPLE USER POINTS (for demo users)
-- =====================================================

-- Note: This assumes demo users exist in the users table
-- Uncomment and modify user IDs as needed

-- INSERT INTO user_points (user_id, points, action, source_type) VALUES
-- ('demo-user-uuid-1', 100, 'complete_profile', 'onboarding'),
-- ('demo-user-uuid-1', 10, 'login', 'engagement'),
-- ('demo-user-uuid-1', 20, 'create_post', 'community'),
-- ('demo-user-uuid-1', 50, 'add_location', 'map'),
-- ('demo-user-uuid-1', 30, 'apply_scholarship', 'scholarship')
-- ON CONFLICT DO NOTHING;

-- =====================================================
-- 6. GAMIFICATION FUNCTIONS
-- =====================================================

-- Function to calculate user level based on total points
CREATE OR REPLACE FUNCTION calculate_user_level(total_points INTEGER)
RETURNS INTEGER AS $$
DECLARE
    user_level INTEGER;
BEGIN
    SELECT level INTO user_level
    FROM level_thresholds
    WHERE total_points >= min_points AND total_points <= max_points
    ORDER BY level DESC
    LIMIT 1;

    RETURN COALESCE(user_level, 1);
END;
$$ LANGUAGE plpgsql;

-- Function to get points needed for next level
CREATE OR REPLACE FUNCTION get_points_to_next_level(current_level INTEGER)
RETURNS INTEGER AS $$
DECLARE
    next_level_min INTEGER;
BEGIN
    SELECT min_points INTO next_level_min
    FROM level_thresholds
    WHERE level = current_level + 1;

    RETURN COALESCE(next_level_min, 0);
END;
$$ LANGUAGE plpgsql;

-- Function to grant points and update user level
CREATE OR REPLACE PROCEDURE grant_user_points(
    p_user_id UUID,
    p_points INTEGER,
    p_action VARCHAR(100),
    p_source_type VARCHAR(100),
    p_source_id UUID DEFAULT NULL
)
LANGUAGE plpgsql AS $$
DECLARE
    total_points INTEGER;
    new_level INTEGER;
BEGIN
    -- Insert points record
    INSERT INTO user_points (user_id, points, action, source_type, source_id)
    VALUES (p_user_id, p_points, p_action, p_source_type, p_source_id);

    -- Calculate total points
    SELECT COALESCE(SUM(points), 0) INTO total_points
    FROM user_points
    WHERE user_id = p_user_id;

    -- Calculate new level
    new_level := calculate_user_level(total_points);

    -- Update user level and points
    UPDATE users
    SET points = total_points,
        level = new_level,
        updated_at = CURRENT_TIMESTAMP
    WHERE id = p_user_id;

    RAISE NOTICE 'Granted % points to user %. New level: %', p_points, p_user_id, new_level;
END $$;

-- =====================================================
-- 7. SEED DATA SUMMARY
-- =====================================================
-- Total badges: 20 (5 common, 5 rare, 5 epic, 5 legendary)
-- Total point actions: 50+ actions across 15 categories
-- Total levels: 100 levels with titles
-- Functions: 3 (calculate_user_level, get_points_to_next_level, grant_user_points)
-- Procedures: 1 (grant_user_points)
-- =====================================================


-- --------------------------------------------------------------------------
-- SEED — wifi có địa điểm thật
-- nguồn: seed_overpass_locations.sql (32 dòng)
-- --------------------------------------------------------------------------

-- Seed wifi pins that belong to a real, named place (Bien Hoa / Dong Nai).
-- Every row is copied from crawlers/wifi_crawler.py (get_bienhoa_wifi_locations)
-- — same name, same coordinates, no invented rows.
-- Idempotent: insert only when no location with the same name exists within
-- 100 m; user-created rows (created_by IS NOT NULL) are never modified.
-- Run: psql "$DB_URL" -f backend/src/database/migrations/seed_overpass_locations.sql

INSERT INTO locations (name, description, category_id, coordinates, address, source_url, is_verified, status, created_at, updated_at)
SELECT v.name, v.description, 6,
       ST_SetSRID(ST_MakePoint(v.lng, v.lat), 4326)::geography,
       v.address, src.source_url, false, 'active', NOW(), NOW()
FROM (VALUES
  ('Công viên Biên Hùng', 'Điểm wifi công cộng tại công viên, khu trung tâm TP. Biên Hòa. Nguồn chính thức: https://www.openstreetmap.org/copyright · Kiểm chứng: 2026-11-26', 10.9155, 106.8245, 'Biên Hòa, Đồng Nai'),
  ('Công viên Dương Tử Giang', 'Điểm wifi công cộng tại công viên, TP. Biên Hòa. Nguồn chính thức: https://www.openstreetmap.org/copyright · Kiểm chứng: 2026-11-26', 10.9485, 106.8350, 'Biên Hòa, Đồng Nai'),
  ('Trạm xe buýt Trung tâm Biên Hòa', 'Điểm wifi công cộng tại trạm xe buýt trung tâm. Nguồn chính thức: https://www.openstreetmap.org/copyright · Kiểm chứng: 2026-11-26', 10.9246, 106.8246, 'Biên Hòa, Đồng Nai'),
  ('Thư viện Đồng Nai', 'Thư viện công cộng — wifi tốc độ cao, khu làm việc. Nguồn chính thức: https://www.openstreetmap.org/copyright · Kiểm chứng: 2026-11-26', 10.9258, 106.8195, 'Biên Hòa, Đồng Nai'),
  ('Nhà Văn Hóa Khu phố 1', 'Trung tâm văn hóa cộng đồng với wifi công cộng. Nguồn chính thức: https://www.openstreetmap.org/copyright · Kiểm chứng: 2026-11-26', 10.9673, 106.8650, 'Biên Hòa, Đồng Nai'),
  ('Trường Đại học Công nghệ Đồng Nai (DNTU)', 'Trường đại học — wifi tốt, khu vực học tập mở. Nguồn chính thức: https://www.openstreetmap.org/copyright · Kiểm chứng: 2026-11-26', 10.9835, 106.8686, 'Biên Hòa, Đồng Nai'),
  ('Quán cà phê Wifi Zone - 30 Tháng 4', 'Quán cà phê với wifi miễn phí, không gian học tập. Nguồn chính thức: https://www.openstreetmap.org/copyright · Kiểm chứng: 2026-11-26', 10.9280, 106.8290, 'Biên Hòa, Đồng Nai'),
  ('Trung tâm Thương mại Hoàng Phúc', 'Trung tâm mua sắm với wifi công cộng. Nguồn chính thức: https://www.openstreetmap.org/copyright · Kiểm chứng: 2026-11-26', 10.9300, 106.8400, 'Biên Hòa, Đồng Nai'),
  ('Bệnh viện Đa khoa Biên Hòa', 'Bệnh viện với wifi công cộng (khu chờ). Nguồn chính thức: https://www.openstreetmap.org/copyright · Kiểm chứng: 2026-11-26', 10.9450, 106.8280, 'Biên Hòa, Đồng Nai'),
  ('Khu công nghiệp Amata', 'Điểm wifi công cộng tại khu công nghiệp Amata. Nguồn chính thức: https://www.openstreetmap.org/copyright · Kiểm chứng: 2026-11-26', 10.8950, 106.9150, 'Biên Hòa, Đồng Nai'),
  ('Long Bình Plaza', 'Điểm wifi công cộng tại trung tâm thương mại Long Bình. Nguồn chính thức: https://www.openstreetmap.org/copyright · Kiểm chứng: 2026-11-26', 10.9150, 106.9250, 'Biên Hòa, Đồng Nai'),
  ('Thư viện Tỉnh Đồng Nai - Thành phố Thủ Dầu Một', 'Thư viện tỉnh — wifi tốt, tài nguyên học tập phong phú. Nguồn chính thức: https://www.openstreetmap.org/copyright · Kiểm chứng: 2026-11-26', 10.8850, 106.7345, 'Thủ Dầu Một, Bình Dương'),
  ('Trường Đại học Nông Lâm TPHCM - Chi nhánh Đồng Nai', 'Điểm wifi campus đại học Nông Lâm, chi nhánh Đồng Nai. Nguồn chính thức: https://www.openstreetmap.org/copyright · Kiểm chứng: 2026-11-26', 10.9200, 106.7500, 'Xuân Lộc, Đồng Nai')
) AS v(name, description, lat, lng, address)
CROSS JOIN (SELECT 'https://www.openstreetmap.org/copyright'::text AS source_url) src
WHERE NOT EXISTS (
  SELECT 1 FROM locations l
  WHERE LOWER(l.name) = LOWER(v.name)
    AND ST_DWithin(l.coordinates, ST_SetSRID(ST_MakePoint(v.lng, v.lat), 4326)::geography, 100)
);


-- --------------------------------------------------------------------------
-- SEED — sách OpenLibrary (tự sinh)
-- nguồn: seed_openlibrary_books.sql (991 dòng)
-- --------------------------------------------------------------------------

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



-- --------------------------------------------------------------------------
-- SCHEMA — vòng đời ghép nối (ImpactMatch + Resource Exchange)
-- nguồn: match_lifecycle.sql
-- --------------------------------------------------------------------------

-- CHECK constraint + DEFAULT id/updated_at cho sponsor_needs & resource_matches,
-- để PATCH /api/impact-match/needs/{id}/status và
-- PATCH /api/resource-exchange/matches/{id}/status chạy được trên production.
-- Idempotent + bọc DO ... EXCEPTION (production đã lệch schema.sql — §41).

DO $$
BEGIN
    IF to_regclass('public.sponsor_needs') IS NOT NULL THEN
        UPDATE sponsor_needs
           SET status = 'open'
         WHERE status IS NULL
            OR LOWER(status) NOT IN ('open', 'matched', 'funded', 'closed');

        IF NOT EXISTS (
            SELECT 1 FROM pg_constraint
             WHERE conname = 'chk_sponsor_needs_status'
               AND conrelid = 'sponsor_needs'::regclass
        ) THEN
            ALTER TABLE sponsor_needs
                ADD CONSTRAINT chk_sponsor_needs_status
                CHECK (status IN ('open', 'matched', 'funded', 'closed'));
        END IF;
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'sponsor_needs status constraint: %', SQLERRM;
END $$;

DO $$
DECLARE id_type TEXT;
BEGIN
    IF to_regclass('public.sponsor_needs') IS NOT NULL THEN
        SELECT data_type INTO id_type FROM information_schema.columns
         WHERE table_schema='public' AND table_name='sponsor_needs' AND column_name='id';
        IF id_type = 'uuid' THEN
            ALTER TABLE sponsor_needs ALTER COLUMN id SET DEFAULT uuid_generate_v4();
        ELSIF id_type = 'text' THEN
            ALTER TABLE sponsor_needs ALTER COLUMN id SET DEFAULT gen_random_uuid()::text;
        END IF;
        ALTER TABLE sponsor_needs ALTER COLUMN updated_at SET DEFAULT NOW();
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'sponsor_needs defaults: %', SQLERRM;
END $$;

DO $$
BEGIN
    IF to_regclass('public.resource_matches') IS NOT NULL THEN
        UPDATE resource_matches
           SET status = 'pending'
         WHERE status IS NULL
            OR LOWER(status) NOT IN ('pending', 'accepted', 'rejected', 'completed');

        IF NOT EXISTS (
            SELECT 1 FROM pg_constraint
             WHERE conname = 'chk_resource_matches_status'
               AND conrelid = 'resource_matches'::regclass
        ) THEN
            ALTER TABLE resource_matches
                ADD CONSTRAINT chk_resource_matches_status
                CHECK (status IN ('pending', 'accepted', 'rejected', 'completed'));
        END IF;
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'resource_matches status constraint: %', SQLERRM;
END $$;

DO $$
DECLARE id_type TEXT;
BEGIN
    IF to_regclass('public.resource_matches') IS NOT NULL THEN
        SELECT data_type INTO id_type FROM information_schema.columns
         WHERE table_schema='public' AND table_name='resource_matches' AND column_name='id';
        IF id_type = 'uuid' THEN
            ALTER TABLE resource_matches ALTER COLUMN id SET DEFAULT uuid_generate_v4();
        ELSIF id_type = 'text' THEN
            ALTER TABLE resource_matches ALTER COLUMN id SET DEFAULT gen_random_uuid()::text;
        END IF;
        ALTER TABLE resource_matches ALTER COLUMN updated_at SET DEFAULT NOW();
        CREATE INDEX IF NOT EXISTS idx_resource_matches_status ON resource_matches(status);
        CREATE INDEX IF NOT EXISTS idx_resource_matches_pair
            ON resource_matches(resource_id, request_id);
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'resource_matches defaults: %', SQLERRM;
END $$;


-- --------------------------------------------------------------------------
-- SCHEMA — like bài viết một lần/người (post_likes)
-- nguồn: add_post_likes.sql
-- --------------------------------------------------------------------------
-- `POST /api/community/posts/{id}/like` từng là
-- `UPDATE posts SET like_count = like_count + 1` vô điều kiện (bấm 10 lần = 10
-- like, không có đường bỏ thích). Bảng `post_likes` ghi (user_id, post_id) duy
-- nhất; trigger đồng bộ `posts.like_count` để mọi chỗ đọc số like vẫn đúng.
-- Idempotent — chạy lại vô hại.

DO $$
BEGIN
    IF to_regclass('public.posts') IS NULL OR to_regclass('public.users') IS NULL THEN
        RAISE WARNING 'post_likes: posts/users chưa tồn tại — bỏ qua';
        RETURN;
    END IF;

    CREATE TABLE IF NOT EXISTS post_likes (
        id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
        user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        post_id UUID NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
        created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
        CONSTRAINT uq_post_likes_user_post UNIQUE (user_id, post_id)
    );

    CREATE INDEX IF NOT EXISTS idx_post_likes_post ON post_likes(post_id);
    CREATE INDEX IF NOT EXISTS idx_post_likes_user ON post_likes(user_id);

    CREATE OR REPLACE FUNCTION sync_post_like_count() RETURNS TRIGGER AS $fn$
    BEGIN
        IF TG_OP = 'INSERT' THEN
            UPDATE posts SET like_count = GREATEST(COALESCE(like_count, 0) + 1, 0)
             WHERE id = NEW.post_id;
            RETURN NEW;
        ELSIF TG_OP = 'DELETE' THEN
            UPDATE posts SET like_count = GREATEST(COALESCE(like_count, 0) - 1, 0)
             WHERE id = OLD.post_id;
            RETURN OLD;
        END IF;
        RETURN NULL;
    END;
    $fn$ LANGUAGE plpgsql;

    DROP TRIGGER IF EXISTS trg_post_likes_sync ON post_likes;
    CREATE TRIGGER trg_post_likes_sync
        AFTER INSERT OR DELETE ON post_likes
        FOR EACH ROW EXECUTE FUNCTION sync_post_like_count();

    RAISE NOTICE 'post_likes: bảng + trigger sẵn sàng';
EXCEPTION WHEN others THEN
    RAISE WARNING 'post_likes setup: %', SQLERRM;
END $$;

-- `bookings` on Supabase drifted: it lost `payment_status` / `amount` /
-- `transaction_id` (AGENTS §41 drift class), so `/api/mentoring/me/bookings`
-- answered 500 `column b.payment_status does not exist`. Restore them
-- idempotently; the code also reads them via `to_jsonb(b)->>'col'` so a
-- missing column never 500s even before this migration runs.
DO $$
BEGIN
    ALTER TABLE bookings ADD COLUMN IF NOT EXISTS "payment_status" VARCHAR(50) DEFAULT 'pending';
    ALTER TABLE bookings ADD COLUMN IF NOT EXISTS "amount" DECIMAL(10,2) DEFAULT 0;
    ALTER TABLE bookings ADD COLUMN IF NOT EXISTS "transaction_id" VARCHAR(255);
    ALTER TABLE bookings ADD COLUMN IF NOT EXISTS "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP;
    RAISE NOTICE 'bookings: payment columns sẵn sàng';
EXCEPTION WHEN others THEN
    RAISE WARNING 'bookings payment columns: %', SQLERRM;
END $$;

-- --------------------------------------------------------------------------
-- DATA — hạ cờ verified không bằng chứng (reset một lần; 1R làm hằng đêm)
-- nguồn: reset_fake_verified.sql
-- --------------------------------------------------------------------------
-- ============================================================================
-- EduMap — Hạ cờ "đã xác minh" (verified) đang bật mà KHÔNG có bằng chứng
--
-- Bối cảnh: seed cũ (`scripts/generate_seed.py` → `seed.sql`) ghi
-- `verified = true` cho 46 POI curated (trường/thư viện/quán). Những dòng này
-- KHÔNG có `verification` record và KHÔNG có `source_url` OSM, nên cờ của chúng
-- chỉ là nhãn trang trí.
--
-- `crawlers/verify_pois.py` chỉ đụng dòng crawler (`created_by IS NULL`) nên nó
-- KHÔNG BAO GIỜ dọn các dòng curated trên. Bước 1R trong
-- `cleanup_production.sql` làm việc đó hằng đêm; file này là bản chạy tay một
-- lần để hạ cờ ngay, không phải chờ workflow.
--
-- Chỉ đụng cờ, KHÔNG xoá dòng, KHÔNG sửa toạ độ/tên/mô tả. Idempotent: chạy
-- lại không đổi gì. Cùng logic với 1R (giữ cờ nếu verification.status =
-- 'confirmed', tức POI đã được OSM + Wikidata đối chiếu thật).
-- ============================================================================

DO $$
DECLARE n int;
BEGIN
    UPDATE map_points
       SET verified = false
     WHERE verified IS TRUE
       AND COALESCE(jsonb_extract_path_text(to_jsonb(map_points), 'verification', 'status'), '') <> 'confirmed';
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'map_points: cleared % unverified badges', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'clear rebadged (map_points): %', SQLERRM;
END $$;

DO $$
DECLARE n int;
BEGIN
    UPDATE locations
       SET is_verified = false
     WHERE is_verified IS TRUE
       AND COALESCE(jsonb_extract_path_text(to_jsonb(locations), 'verification', 'status'), '') <> 'confirmed';
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'locations: cleared % unverified badges', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'clear rebadged (locations): %', SQLERRM;
END $$;

-- Kiểm tra nhanh sau khi chạy:
--   SELECT count(*) FILTER (WHERE verified) AS still_verified,
--          count(*) FILTER (WHERE verified AND verification->>'status' = 'confirmed') AS proven
--   FROM map_points;
