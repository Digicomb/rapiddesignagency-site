-- Project inquiries from the rapiddesignagency.com form.
-- Lives in the shared Supabase project, so names are prefixed with rda_ to stay separate.
-- Run once in the Supabase dashboard: SQL Editor -> New query -> paste -> Run.
--
-- Security model: the website uses the public (publishable/anon) key. Visitors can
-- INSERT an inquiry, but cannot read, update or delete any rows. View inquiries in the
-- dashboard (Table Editor) or with the service_role key, which never goes in the site.

-- ---------------------------------------------------------------------------
-- 1. Table
-- ---------------------------------------------------------------------------

create table if not exists public.rda_inquiries (
	id uuid primary key default gen_random_uuid(),
	name text not null,
	email text not null,
	business_name text not null,
	current_site text,
	need text,
	timeline text,
	message text not null,
	source text,
	created_at timestamptz not null default now(),

	constraint rda_inquiry_name_length check (char_length(name) between 1 and 120),
	constraint rda_inquiry_email_format check (email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
	constraint rda_inquiry_email_length check (char_length(email) <= 254),
	constraint rda_inquiry_business_length check (char_length(business_name) between 1 and 120),
	constraint rda_inquiry_site_length check (char_length(current_site) <= 253),
	constraint rda_inquiry_need_length check (char_length(need) <= 80),
	constraint rda_inquiry_timeline_length check (char_length(timeline) <= 80),
	constraint rda_inquiry_message_length check (char_length(message) between 1 and 4000),
	constraint rda_inquiry_source_length check (char_length(source) <= 60)
);

alter table public.rda_inquiries enable row level security;

-- Only allow inserts from the website; no select/update/delete policies exist,
-- so the public key cannot read inquiries back.
revoke all on public.rda_inquiries from anon, authenticated;
grant insert (name, email, business_name, current_site, need, timeline, message, source)
	on public.rda_inquiries to anon, authenticated;

drop policy if exists "Website visitors can send an inquiry" on public.rda_inquiries;
create policy "Website visitors can send an inquiry"
	on public.rda_inquiries
	for insert
	to anon, authenticated
	with check (true);

-- ---------------------------------------------------------------------------
-- 2. Email notification via Resend
-- ---------------------------------------------------------------------------

create extension if not exists pg_net with schema extensions;

-- Settings are stored in Supabase Vault (encrypted). 'resend_api_key' is shared with the
-- other sites and already exists. Set the other two ONCE by running the block below
-- (digicomb.com is already verified in Resend).
-- To change a value later: Project Settings -> Vault, or
--   select vault.update_secret((select id from vault.secrets where name = 'rda_inquiry_notify_to'), 'new@example.com');
--
-- select vault.create_secret('kelly.orr@gmail.com', 'rda_inquiry_notify_to');
-- select vault.create_secret('Rapid Design Agency <notifications@digicomb.com>', 'rda_inquiry_notify_from');

create or replace function public.notify_rda_inquiry()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
	api_key text;
	notify_to text;
	notify_from text;
	body_text text;
begin
	select decrypted_secret into api_key from vault.decrypted_secrets where name = 'resend_api_key';
	select decrypted_secret into notify_to from vault.decrypted_secrets where name = 'rda_inquiry_notify_to';
	select decrypted_secret into notify_from from vault.decrypted_secrets where name = 'rda_inquiry_notify_from';

	-- Not configured yet: keep the inquiry, skip the email.
	if api_key is null or notify_to is null or notify_from is null then
		return new;
	end if;

	-- Plain text only, so nothing a visitor types can inject HTML into the email.
	body_text := concat_ws(E'\n',
		'New project inquiry from rapiddesignagency.com',
		'',
		'Name:      ' || new.name,
		'Email:     ' || new.email,
		'Business:  ' || new.business_name,
		'Website:   ' || coalesce(new.current_site, '-'),
		'Needs:     ' || coalesce(new.need, '-'),
		'Timeline:  ' || coalesce(new.timeline, '-'),
		'Sent:      ' || to_char(new.created_at at time zone 'America/New_York', 'YYYY-MM-DD HH24:MI TZ'),
		'',
		new.message,
		'',
		'-- Reply to this email to answer ' || new.name || ' directly.'
	);

	-- Asynchronous: the HTTP call runs after the insert commits and never blocks the visitor.
	perform net.http_post(
		url := 'https://api.resend.com/emails',
		headers := jsonb_build_object(
			'Authorization', 'Bearer ' || api_key,
			'Content-Type', 'application/json'
		),
		body := jsonb_build_object(
			'from', notify_from,
			'to', jsonb_build_array(notify_to),
			'reply_to', new.email,
			'subject', 'New project inquiry: ' || left(new.business_name, 60),
			'text', body_text
		)
	);

	return new;
end;
$$;

revoke all on function public.notify_rda_inquiry() from public, anon, authenticated;

drop trigger if exists rda_inquiry_notify on public.rda_inquiries;
create trigger rda_inquiry_notify
	after insert on public.rda_inquiries
	for each row
	execute function public.notify_rda_inquiry();
