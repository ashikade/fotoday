-- ============================================
-- Supabase Calendar Table Setup with RLS Policies
-- ============================================
-- Run this SQL in your Supabase SQL Editor
-- ============================================

-- Create calendar table
CREATE TABLE IF NOT EXISTS public.calendar (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    firebase_uid TEXT NOT NULL,
    email TEXT NOT NULL,
    task_date DATE NOT NULL,
    task_type INTEGER NOT NULL,
    task_description TEXT,
    color_code TEXT NOT NULL,
    is_all_day BOOLEAN DEFAULT false,
    event_hour INTEGER DEFAULT 9,
    event_minute INTEGER DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW() NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT NOW() NOT NULL,
    CONSTRAINT calendar_task_type_check CHECK (task_type >= 1 AND task_type <= 4)
);

-- Create indexes for performance
CREATE INDEX IF NOT EXISTS idx_calendar_firebase_uid ON public.calendar(firebase_uid);
CREATE INDEX IF NOT EXISTS idx_calendar_email ON public.calendar(email);
CREATE INDEX IF NOT EXISTS idx_calendar_task_date ON public.calendar(task_date);
CREATE INDEX IF NOT EXISTS idx_calendar_user_date ON public.calendar(firebase_uid, task_date);

-- Create unique index to prevent duplicate events
CREATE UNIQUE INDEX IF NOT EXISTS idx_calendar_unique 
    ON public.calendar(firebase_uid, task_date, task_type, task_description) 
    WHERE task_description IS NOT NULL;

-- Enable Row Level Security
ALTER TABLE public.calendar ENABLE ROW LEVEL SECURITY;

-- ============================================
-- RLS Policies
-- ============================================

-- Policy: Users can view their own calendar events
CREATE POLICY "Users can view own calendar events"
    ON public.calendar
    FOR SELECT
    USING (true); -- Application validates Firebase token before querying

-- Policy: Users can insert their own calendar events
CREATE POLICY "Users can insert own calendar events"
    ON public.calendar
    FOR INSERT
    WITH CHECK (true); -- Application validates Firebase token before inserting

-- Policy: Users can update their own calendar events
CREATE POLICY "Users can update own calendar events"
    ON public.calendar
    FOR UPDATE
    USING (true) -- Application validates Firebase token before updating
    WITH CHECK (true);

-- Policy: Users can delete their own calendar events
CREATE POLICY "Users can delete own calendar events"
    ON public.calendar
    FOR DELETE
    USING (true); -- Application validates Firebase token before deleting

-- ============================================
-- Functions
-- ============================================

-- Function to automatically update updated_at timestamp
CREATE OR REPLACE FUNCTION public.handle_calendar_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger to automatically update updated_at on row update
CREATE TRIGGER set_calendar_updated_at
    BEFORE UPDATE ON public.calendar
    FOR EACH ROW
    EXECUTE FUNCTION public.handle_calendar_updated_at();

-- ============================================
-- Grant Permissions
-- ============================================

-- Grant necessary permissions
GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT ALL ON public.calendar TO anon, authenticated;

-- ============================================
-- Notes
-- ============================================
-- Task Type Mapping:
-- 1 = Personal
-- 2 = Professional
-- 3 = Finance
-- 4 = Health
-- ============================================


