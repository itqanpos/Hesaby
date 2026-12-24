# الميجريشنز

أي rebuild لقاعدة من الأول بيبدأ من `ci/schema/public_schema.sql` (snapshot الـschema الحقيقي)، وبعدها بيتطبق الميجريشنز اللي اسمها أكبر من `ci/schema/BASELINE` بس — اللي قبل الـbaseline تاريخ متطبّق على قاعدة حية، وممنوع إعادة ترقيمه أو تسميته من جديد.

**قرار ٢٤ ديسمبر ٢٠٢٦ (محمد):** تغيير `company_members.user_id` مسموح للمالك والأدمن بس، وممنوع لأي حد تاني — `guard_role_change()` في الإنتاج بيطبّق ده، و`supabase/tests/guard_tenant_functions_test.sql` فحص ٤ و٤ب بيثبتوه.
