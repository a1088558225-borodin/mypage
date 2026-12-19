-- 방문자 수: 날짜별 숫자만 저장 (이름·IP 등 개인정보 없음)
create table if not exists public.site_visits (
  day date primary key,
  visits bigint not null default 0
);

-- 외부에서 표를 직접 읽거나 고치지 못하게 잠금
alter table public.site_visits enable row level security;
revoke all on public.site_visits from anon, authenticated;

-- 홈페이지는 이 함수로만 숫자를 1 올리거나 조회할 수 있음
create or replace function public.record_visit(is_new boolean)
returns json
language plpgsql
security definer
set search_path = ''
as $$
declare
  d date := (now() at time zone 'Asia/Seoul')::date;
begin
  if is_new then
    insert into public.site_visits as v (day, visits) values (d, 1)
    on conflict (day) do update set visits = v.visits + 1;
  end if;
  return json_build_object(
    'today', coalesce((select s.visits from public.site_visits s where s.day = d), 0),
    'total', coalesce((select sum(s.visits) from public.site_visits s), 0)
  );
end;
$$;

revoke all on function public.record_visit(boolean) from public;
grant execute on function public.record_visit(boolean) to anon, authenticated;

notify pgrst, 'reload schema';

-- 실행 결과 확인용: 두 표 모두 '잠금'이 true 여야 정상
select c.relname as "표", c.relrowsecurity as "잠금",
  (select count(*) from pg_policies p
    where p.schemaname = 'public' and p.tablename = c.relname
      and p.cmd in ('SELECT', 'ALL')) as "읽기 허용 규칙 수"
from pg_class c
where c.oid in ('public.site_visits'::regclass, 'public.inquiries'::regclass);
