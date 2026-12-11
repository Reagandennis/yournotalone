-- Behaviour tests for 0041_ios_push (therapy-session news pushed to
-- iPhones). Run with supabase/tests/run.sh 0041_ios_push (throwaway
-- Postgres; never against the live project). Each check is recorded in
-- tests.results; the script fails at the end if any check failed.
--
-- Pushes to session-push land in net.http_request_queue (pg_net stand-in).

\set ON_ERROR_STOP 1
set client_min_messages = warning;
\o /dev/null

-- ── Harness ──────────────────────────────────────────────────────────
create schema if not exists tests;
grant usage on schema tests to anon, authenticated, service_role;
create table if not exists tests.results (n serial primary key, label text not null, ok boolean not null, detail text);
grant all on tests.results to anon, authenticated, service_role;
grant all on sequence tests.results_n_seq to anon, authenticated, service_role;
truncate tests.results;

create or replace function tests.check(p_ok boolean, p_label text, p_detail text default null)
returns void language plpgsql as $$
begin
  insert into tests.results (label, ok, detail) values (p_label, coalesce(p_ok, false), p_detail);
  if not coalesce(p_ok, false) then
    raise warning 'FAIL: % %', p_label, coalesce('(' || p_detail || ')', '');
  end if;
end;
$$;

create or replace function tests.err(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return null;
exception when others then
  return sqlstate || ': ' || sqlerrm;
end;
$$;

create or replace function tests.throws(p_sql text, p_pattern text, p_label text)
returns void language plpgsql as $$
declare
  e text := tests.err(p_sql);
begin
  perform tests.check(e is not null and e ilike p_pattern, p_label, coalesce(e, 'no error'));
end;
$$;

create or replace function tests.uid(p_email text) returns uuid
language sql stable security definer as $$
  select id from auth.users where email = p_email;
$$;

create or replace function tests.user(p_email text, p_confirmed boolean default true, p_meta jsonb default '{}')
returns uuid language sql as $$
  insert into auth.users (email, email_confirmed_at, raw_app_meta_data)
  values (p_email, case when p_confirmed then now() end, p_meta)
  returning id;
$$;

create or replace function tests.login(p_email text) returns void language sql as $$
  select set_config('request.jwt.claims',
    jsonb_build_object('sub', tests.uid(p_email), 'role', 'authenticated', 'email', p_email)::text, false);
$$;
create or replace function tests.logout() returns void language sql as $$
  select set_config('request.jwt.claims', '{"role": "anon"}', false);
$$;

-- ── Helpers for this file ────────────────────────────────────────────
create or replace function tests.key_hash(p_key text) returns text language sql immutable as $$
  select encode(sha256(convert_to(p_key, 'UTF8')), 'hex');
$$;

create or replace function tests.device(p_key text) returns public.notification_devices
language sql stable security definer as $$
  select * from public.notification_devices where key_hash = tests.key_hash(p_key);
$$;

-- Queues a notification as the database itself would, returning its id.
create or replace function tests.notify(
  p_email text, p_kind text, p_request text default 'req-1',
  p_created timestamptz default now())
returns bigint language sql security definer as $$
  insert into public.app_notifications (user_id, kind, data, created_at)
  values (tests.uid(p_email), p_kind,
          jsonb_build_object('request_id', p_request, 'role', 'client',
                             'scheduled_at', now() + interval '2 days',
                             'duration_minutes', 50, 'topic', 'Grief & loss',
                             'counterpart', 'Dr A'),
          p_created)
  returning id;
$$;

-- Requests to session-push queued since [p_after].
create or replace function tests.pushes_since(p_after bigint) returns integer
language sql stable security definer as $$
  select count(*)::integer from net.http_request_queue
  where id > p_after and url like '%session-push%';
$$;

create or replace function tests.last_request() returns bigint
language sql stable security definer as $$
  select coalesce(max(id), 0) from net.http_request_queue;
$$;

-- Devices session_push_targets() names for a notification (key hashes).
create or replace function tests.targets(p_id bigint) returns text[]
language sql security definer as $$
  select coalesce(array_agg(d ->> 'key_hash' order by d ->> 'key_hash'), '{}')
  from jsonb_array_elements(public.session_push_targets(p_id) -> 'devices') d;
$$;

\set key_a 'ann-iphone-key-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
\set key_b 'ann-android-key-bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
\set key_c 'ben-iphone-key-cccccccccccccccccccccccccccccccccccc'
\set token_a 'ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789'

delete from vault.secrets where name in ('session_push_secret', 'session_push_url');
select tests.user('ann@push.test');
select tests.user('ben@push.test');

-- ── Registering a token ──────────────────────────────────────────────
select tests.login('ann@push.test');
set role authenticated;
select public.register_notification_device(:'key_a', 'ios');
select public.register_notification_device(:'key_b', 'android');
select public.set_notification_device_push(:'key_a', :'token_a', 'sandbox', 'fr-FR', 'Europe/Paris');
reset role;

select tests.check((tests.device(:'key_a')).apns_token = lower(:'token_a'), 'token: stored lower-case');
select tests.check((tests.device(:'key_a')).apns_env = 'sandbox', 'token: environment stored');
select tests.check((tests.device(:'key_a')).locale = 'fr-FR'
                   and (tests.device(:'key_a')).time_zone = 'Europe/Paris', 'token: language and time zone stored');
select tests.check((tests.device(:'key_a')).collected_through = 0, 'device: collected_through starts at 0');

set role authenticated;
select tests.throws($$select public.set_notification_device_push('$$ || :'key_a' || $$', 'not-a-token')$$,
  '22023%push token%', 'token: a malformed token is refused');
select tests.throws($$select public.set_notification_device_push('$$ || :'key_a' || $$', '$$ || :'token_a' || $$', 'staging')$$,
  '22023%environment%', 'token: an unknown environment is refused');
-- An odd language or zone is dropped, not refused.
select public.set_notification_device_push(:'key_a', :'token_a', 'sandbox', 'fr FR; drop', 'Europe/Paris'' or 1=1');
reset role;
select tests.check((tests.device(:'key_a')).locale is null and (tests.device(:'key_a')).time_zone is null
                   and (tests.device(:'key_a')).apns_token = lower(:'token_a'),
  'token: odd language and zone dropped, token kept');

set role authenticated;
select public.set_notification_device_push(:'key_a', :'token_a', 'sandbox', 'fr-FR', 'Europe/Paris');
reset role;

-- Not signed in: refused. Someone else's key: nothing changes.
select tests.logout();
set role anon;
select tests.throws($$select public.set_notification_device_push('x', null)$$,
  '42501%', 'token: anon may not call set_notification_device_push');
reset role;

select tests.login('ben@push.test');
set role authenticated;
select public.set_notification_device_push(:'key_a', null);
reset role;
select tests.check((tests.device(:'key_a')).apns_token = lower(:'token_a'), 'token: another account can''t touch my install');

-- The same phone, now with Ben signed in: the token moves to his install.
set role authenticated;
select public.register_notification_device(:'key_c', 'ios');
select public.set_notification_device_push(:'key_c', :'token_a', 'production', 'en', 'Africa/Nairobi');
reset role;
select tests.check((tests.device(:'key_a')).apns_token is null
                   and (tests.device(:'key_c')).apns_token = lower(:'token_a'),
  'token: claimed by another install moves there');

-- And back to Ann (and Ben turns his off).
set role authenticated;
select public.set_notification_device_push(:'key_c', null);
reset role;
select tests.check((tests.device(:'key_c')).apns_token is null and (tests.device(:'key_c')).apns_env is null,
  'token: null turns pushes off');
select tests.login('ann@push.test');
set role authenticated;
select public.set_notification_device_push(:'key_a', :'token_a', 'sandbox', 'fr-FR', 'Europe/Paris');
reset role;

-- ── The trigger ──────────────────────────────────────────────────────
select tests.last_request() as before \gset
select tests.notify('ann@push.test', 'session_booked');
select tests.check(tests.pushes_since(:before) = 0, 'trigger: nothing sent without the Vault secret');

select vault.create_secret('s3cret', 'session_push_secret');
select tests.last_request() as before \gset
select tests.notify('ann@push.test', 'session_booked') as n1 \gset
select tests.check(tests.pushes_since(:before) = 1, 'trigger: an iPhone with a token gets a push request');
select tests.check(
  (select url = 'https://zpcfavemnvfhqaxqhmri.supabase.co/functions/v1/session-push'
          and headers ->> 'Authorization' = 'Bearer s3cret'
          and (body ->> 'notification_id')::bigint = :n1
   from net.http_request_queue where id > :before order by id desc limit 1),
  'trigger: posts the notification id with the shared secret');

select tests.last_request() as before \gset
select tests.notify('ben@push.test', 'session_booked');
select tests.check(tests.pushes_since(:before) = 0, 'trigger: no request for someone without an iPhone token');

select vault.create_secret('https://example.test/functions/v1/session-push', 'session_push_url');
select tests.last_request() as before \gset
select tests.notify('ann@push.test', 'session_changed') as n2 \gset
select tests.check(
  (select url from net.http_request_queue where id > :before order by id desc limit 1)
    = 'https://example.test/functions/v1/session-push',
  'trigger: the Vault URL wins over the default');

-- ── Targets and done ─────────────────────────────────────────────────
select tests.login('ann@push.test');
set role authenticated;
select tests.throws($$select public.session_push_targets(1)$$, '42501%', 'targets: not for signed-in people');
select tests.throws($$select public.session_push_done(1, '{}')$$, '42501%', 'done: not for signed-in people');
reset role;

set role service_role;
select tests.check(tests.targets(:n1) = array[tests.key_hash(:'key_a')], 'targets: the iPhone only, not the Android phone');
select tests.check(
  (select d = jsonb_build_object('key_hash', tests.key_hash(:'key_a'), 'token', lower(:'token_a'),
                                 'env', 'sandbox', 'locale', 'fr-FR', 'time_zone', 'Europe/Paris')
   from jsonb_array_elements(public.session_push_targets(:n1) -> 'devices') d),
  'targets: token, environment, language and zone per device');
select tests.check(public.session_push_targets(:n1) ->> 'kind' = 'session_booked'
                   and public.session_push_targets(:n1) -> 'data' ->> 'request_id' = 'req-1',
  'targets: the notification''s facts');
select tests.check(public.session_push_targets(999999999) is null, 'targets: null for a notification that''s gone');

select public.session_push_done(:n1, array[tests.key_hash(:'key_a')], '{}',
                                jsonb_build_object(tests.key_hash(:'key_a'), 'production'));
select tests.check(tests.targets(:n1) = '{}', 'done: a pushed device isn''t a target again');
select tests.check((tests.device(:'key_a')).apns_env = 'production', 'done: environment fixed');
reset role;

-- ── The app's sync ───────────────────────────────────────────────────
select tests.logout();
set role anon;
select public.device_session_sync(:'key_a', :n1 - 1) as synced \gset
reset role;
select tests.check(
  (select bool_and(case when (x ->> 'id')::bigint = :n1 then (x ->> 'pushed')::boolean
                        else not (x ->> 'pushed')::boolean end)
   from jsonb_array_elements((:'synced'::jsonb) -> 'notifications') x),
  'sync: pushed news is marked, the rest isn''t');
select tests.check((:'synced'::jsonb) ?& array['registered', 'notifications', 'upcoming', 'active'],
  'sync: the same shape as before');
select tests.check((tests.device(:'key_a')).collected_through = :n2, 'sync: collected_through moves up');

-- Collected already: not pushed.
set role service_role;
select tests.check(tests.targets(:n2) = '{}', 'targets: not to a phone that already collected it');
reset role;

-- ── Reminders the phone scheduled itself ─────────────────────────────
-- Booked a while ago; the phone has synced since, so it has its own reminder.
select tests.notify('ann@push.test', 'session_booked', 'req-2', now() - interval '1 hour') as booked \gset
set role anon;
select public.device_session_sync(:'key_a', :n2);
reset role;
select tests.notify('ann@push.test', 'session_reminder', 'req-2') as reminder1 \gset
set role service_role;
select tests.check(tests.targets(:reminder1) = '{}', 'reminder: not pushed to a phone that synced after booking');
reset role;

-- Moved since the phone last synced: it may have the old time only.
select tests.notify('ann@push.test', 'session_changed', 'req-2', now() + interval '1 minute');
select tests.notify('ann@push.test', 'session_reminder', 'req-2') as reminder2 \gset
set role service_role;
select tests.check(tests.targets(:reminder2) = array[tests.key_hash(:'key_a')],
  'reminder: pushed when the session moved after the phone''s last sync');
-- A reminder for another session the phone never saw booked.
reset role;
select tests.notify('ann@push.test', 'session_reminder', 'req-unknown') as reminder3 \gset
set role service_role;
select tests.check(tests.targets(:reminder3) = array[tests.key_hash(:'key_a')],
  'reminder: pushed when there''s no booking to go by');

-- ── Dead tokens and sign-out ─────────────────────────────────────────
select public.session_push_done(:reminder2, '{}', array[tests.key_hash(:'key_a')]);
reset role;
select tests.check((tests.device(:'key_a')).apns_token is null, 'done: a dead token is forgotten');
select tests.last_request() as before \gset
select tests.notify('ann@push.test', 'session_cancelled');
select tests.check(tests.pushes_since(:before) = 0, 'trigger: no push once the token is gone');

select tests.check(exists (select 1 from public.app_notification_pushes where key_hash = tests.key_hash(:'key_a')),
  'pushes: recorded per device');
select tests.login('ann@push.test');
set role authenticated;
select public.unregister_notification_device(:'key_a');
select tests.check(tests.err('select * from public.app_notification_pushes') like '42501%',
  'pushes: the table is closed to signed-in people');
reset role;
select tests.check(not exists (select 1 from public.app_notification_pushes where key_hash = tests.key_hash(:'key_a')),
  'pushes: go with the device on sign-out');

delete from vault.secrets where name in ('session_push_secret', 'session_push_url');

-- ── Result ───────────────────────────────────────────────────────────
\o
select count(*) filter (where ok) as passed, count(*) filter (where not ok) as failed from tests.results;
select label, detail from tests.results where not ok order by n;
do $$
declare
  f integer := (select count(*) from tests.results where not ok);
begin
  if f > 0 then
    raise exception '% check(s) failed', f;
  end if;
end;
$$;
