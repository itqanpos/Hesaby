-- Read-only checks after 202612080004. Nothing here writes.
-- Run before the migration to see which columns are already there, and after
-- it to confirm all six exist.

-- 1) Which of the six identity columns the table has right now.
select c.column_name,
       c.data_type,
       c.is_nullable
  from information_schema.columns c
 where c.table_schema = 'public'
   and c.table_name = 'companies'
   and c.column_name in (
     'legal_name',
     'tax_number',
     'commercial_register',
     'phone',
     'email',
     'address'
   )
 order by c.column_name;

-- 2) How many of the six are present. The migration is done when this is 6.
select count(*) as identity_columns_present
  from information_schema.columns
 where table_schema = 'public'
   and table_name = 'companies'
   and column_name in (
     'legal_name',
     'tax_number',
     'commercial_register',
     'phone',
     'email',
     'address'
   );

-- 3) What each company has stored today, so an empty invoice header is
--    explained by the data and not guessed at.
select id,
       name,
       legal_name,
       tax_number,
       commercial_register,
       phone,
       email,
       address
  from public.companies
 order by name;
