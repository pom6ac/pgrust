# План поддержки сервера 1С 8.3.27.2490 в pgrust

## 1. Резюме и приёмка

**Первый шаг — составить тесты двоичного обмена по коду 1С.** Для Debian arm64 тело параметра и результата — UTF-16LE без внутренней длины и терминатора. На [эталоне Э](1c-reference-oracle.md) проверены 166 примеров и четыре сочетания форматов. У клиента 2490 проверить фактический Bind. При подтверждении двоичного `$2` заменить у двух типов четыре функции `RECEIVE` и `SEND` в одном встроенном расширении. Общий протокол PostgreSQL, кодировку соединения и движок B-tree оставить без изменений.

План от 28.12.2026 для `main`, `df8a9bb44e`. В отчётах стенда указан pgrust 0.4-beta **build 20911cc**, PostgreSQL 18.6, aarch64. Совпадение этих сборок не установлено. Результаты изолированных SQL-проб Э отмечены отдельно. Проверки с клиентом 2490 ещё предстоят.

| Этап | Что должно получиться и чем доказать | Дополнительно, чел.-дни | От старта |
|---|---|---:|---:|
| M1. Открыть Конфигуратор | Клиент и сервер 2490. В окне открыта именно `pgrust_ib2`, после закрытия вход повторяется. В соответствующей сессии ТЖ и журнале БД пройден INSERT с `$2`, нет 22021 и следующего фатального отказа. Воспроизведение Bind проходит в обе стороны. | 3,5–7 | **3,5–7** |
| M2. Загрузить и выгрузить | Новая ИБ с согласованным непустым CF проходит `/LoadCfg`, `/UpdateDBCfg`, повторный вход и `/DumpDBCfg`. Коды 0, чистые журналы, получен непустой CF. Загрузка выгрузки в другую чистую ИБ воспроизводит объекты и реквизиты исходной конфигурации, в БД появились соответствующие прикладные таблицы. | 3–6 | **6,5–13** |
| M3. Работать с данными | В режиме «Предприятие» записать, изменить, перечитать после входа и найти контрольные элементы. На эталоне и форке совпадают найденные ключи, порядок, группы равенства, отказы UNIQUE и результаты с индексом и без него. Сохранены результаты SQL, планы и протокол сценария 1С. | 6–11 | **12,5–24** |

Оценка на одного разработчика при доступных двух стендах, тестовой конфигурации и возможности поставить свой бинарник. Включает регрессию. M2 и M3 — оценка для одного небольшого прикладного сценария. Без трассы после 22021 нет верхней границы по новым несовместимостям. Условные работы из §3 добавляются только по факту, один раз к первому затронутому этапу.

### На что опирается план

Пути стенда указаны от `/Users/rvinogradov/projects/1c-pgrust`. Короткие обозначения ниже используются в ведомости.

- **П** — `state/mchar-probe.md`, SQL платформы и контрольные исключения. Без каждого из `mchar`, `fasttrun`, `fulleq` по очереди получали 0A000, ibcmd завершался с 255. В пробе 10 достаточно двух типов с typmod, пяти сравнений и компаратора B-tree для mvarchar, семейства, класса по умолчанию и `mvarchar_like` с `~~`. Два других скрипта содержали только комментарии. В `ib_probe13` зафиксированы 72 таблицы, 82 действительных B-tree, 6 строк Params и 1 DBSchema. Это контроль создания пустой ИБ.
- **Б** — `state/mchar-binary-io.md`, журнал БД и `/Out`. У `pgrust_ib2` физическая БД `ib_mchar2`, подтверждены 72 таблицы и 6 строк Params. После устранения 42883 пакетный вход упал на `INSERT INTO _DbCopiesInfoBaseUse (_Id,_Description) VALUES($1,$2)`, где столбцы имеют типы `bytea` и `mvarchar(256)`. Контекст ошибки 22021 — параметр `$2`. Значение `7800` в `probe/binary-io.pl` синтетическое. Формат Bind и байты реального `$2` не измерены.
- **Л** — `state/locality-launch-diff.md`, ТЖ клиента, rmngr и rphost. Прямой запуск 1859 останавливался на ошибке потока у менеджера, 2490 дошёл до SQL. Запуск из списка 2490 ещё требует интерактивного подтверждения. `README.md` стенда описывает старую `pgrust_ib` и подключение к БД через `127.0.0.1:5454` с Mac или `pgrust:5432` из 1С. Цель M1 взята из Б.
- **Д** — сверены распакованные control и SQL из [Postgres Pro 1С 18.6-1, bookworm amd64](https://repo.postgrespro.ru/1c/archive/1c-18.6/debian/pool/main/p/postgrespro-1c-18/postgrespro-1c-18-contrib_18.6-1.bookworm_amd64.deb), SHA-256 пакета `ac7ae121a30e424337afdd03218fa8359d83307d4c149201ef41770b19e2e5df`. В `/opt/pgpro/1c-18/share/extension/` см. `mchar--2.3.sql` строки 5–106, 141–165, 239–268, 1150–1165, 1216–1349, `fulleq--2.0.sql`, `fasttrun--2.0.sql`. Это дополнительный источник DDL для другой поставки. Совпадение поведения версий 2.3 и 2.2.2 не установлено.
- **И** — исходники 1С `~/Downloads/postgresql_18.6_13_sources.zip`, SHA-256 архива `04d67ede6c8adfcaec6d4dbb910c7395b87556fecd2cf751313d9971a8917c18`. Локальный корень — `.vendor/1c-pg-18.6/`. В `sources/` лежат база `postgresql-18.6/` (`configure:585`) и `0001-1C_FULL.patch` (SHA-256 `13ad948a729ccb26a7c890a53662053506109d917e12fa263c18f614dfbe1b6d`). Проверка `git apply --check` на этой базе прошла. Патч применён только в сборочной стадии Docker для Э.
- **Э** — [собранный эталон из И](1c-reference-oracle.md) на Debian 12 arm64 с `mchar` 2.2.2, `fasttrun` и `fulleq` 2.0. Логи и полные байты в `.vendor/ref-artifacts/`.
- **З** — временные `probe/extension/*.control`, `probe/extension/{mchar--2.3,fasttrun--2.0,fulleq--2.0}.sql`, `probe/smoke.sql`, `probe/binary-io.pl`, `scripts/install-probe.sh`. Успешные проверки З не задают желаемую семантику M3.

## 2. Разбор кода и точки изменения

Пути `crates/` ниже от корня pgrust. Ссылки К1–К8 в ведомости раскрывают файлы и функции. Имена будущих функций расширений взяты из И. Существующие точки подключения указаны в К1–К8.

### Как это сделано у 1С

Номера после имён файлов в этой таблице и далее в описании И — **сквозные строки патча** до применения. Файлы расширений указаны от `contrib/`, файлы ядра от `src/backend/`, если не указан другой путь. Пометка «база» означает строки файла в `sources/postgresql-18.6/`.

| Требование 1С | Где в И и как работает | Что реализовать или проверить в pgrust |
|---|---|---|
| Установка трёх расширений | `contrib/Makefile` 26–36, `fasttrun/fasttrun.control` 2902–2906, `fulleq/fulleq.control` 3285–3289, `mchar/mchar.control` 7940–7945. Все три relocatable и trusted. | К1 `stage_contrib`, `CreateExtension`, К2 `register_builtin_library`. Проверить версии, права, владение и разрешение символов. |
| Два строковых типа | `mchar/mchar--2.2.2.sql` 6176–6269, 7303–7317. Переменная длина, STORAGE extended, строгие I/O, общий typmod, неявные приведения в обе стороны. | К2–К3 `DefineType`, `CreateCast`, собственные функции в `mchar/src/funcs.rs`. |
| Текст и длина | `mchar/mchar_io.c` 8055–8302, `mchar/mchar_recode.c` 10210–10226, 10283–10301. Вход проверяет кодировку БД, ICU преобразует её в UChar и обратно. | К3 `mchartypmod_in/out`, `mchar_in/out`, `mvarchar_in/out`, самоприведения. Р5 проверяет усечение и дополнение. |
| Двоичный Bind и DataRow | `mchar/mchar.h` 7962–7987, `mchar/mchar_io.c` 8307–8354, 8359–8393. В сообщении только данные UChar и, для фиксированной ширины, дополнение. | К2, К4 `mchar_recv/send`, `mvarchar_recv/send`. Проверить `exec_bind_message` и `receive_slot` по Р1. |
| Сравнения и UNIQUE | `mchar/mchar_op.c` 9423–9487, 9561–9606, 9740–9834. В `mchar--2.2.2.sql` 7369–7421 семейство B-tree `icase_ops` связывает стратегии 1–5 с процедурой 1 для каждой пары. | К6–К7 `DefineOpClass`, `mchar_icase_cmp`, `mvarchar_icase_cmp`, `mc_mv_icase_cmp`, `mv_mc_icase_cmp`. Из одного порядка вывести сравнения и сверить `bt_check_unique`. |
| LIKE и ESCAPE | `mchar/mchar_like.c` 8479–8497, 8564–8819, 8932–9016, `mchar--2.2.2.sql` 6304–6313, 6397–6411. `parser/gram.y` 25966–26037 меняет поиск функции. | К5 `mchar_like`, `mvarchar_like`, отрицания и по факту `mvarchar_like_escape`. Проверить разрешение в `transformAExprOp`. |
| LANGUAGE в одинарных кавычках | Изменение `CreatePLangStmt` в источнике не найдено. База `src/backend/parser/gram.y` 5100–5118, 17327, 17632–17635 требует `name → ColId`, строковый литерал не подходит. | К5 оставить `reduce_cold` и `CreateProceduralLanguage` как есть. В Р2 сверить SQLSTATE для `'plpgsql'` и контроль с идентификатором. |
| Равенство с NULL | `fulleq/fulleq.c` 3180–3209, 3236–3261, `fulleq--2.0.sql.in` 3122–3144, `generate.sh` 3316–3345. Строковые варианты в `mchar/mchar_op.c` 9836–9867 и `mchar--2.2.2.sql` 7456–7502. | К8 `isfulleq_*`, оператор `==`, при необходимости `fullhash_*`. Проверить NULL и JOIN по Р7. |
| Очистка временной таблицы | `fasttrun/fasttrun--2.0.sql` 2788–2790, `fasttrun/fasttrun.c` 2832–2895, база `src/backend/catalog/heap.c` 3616–3694. | К8 `fasttruncate` → `isTempNamespace` → `heap_truncate`. Проверить ROLLBACK, индексы и статистику. |

### К1. Файлы расширения и каталоги

- `crates/backend/main/main_main/build.rs`, `stage_share` → `stage_contrib` копируют файлы из `crates/contrib/<модуль>/extension/` в `share/extension` сборки. Нужны обычные `имя.control` с `default_version` и `имя--версия.sql`. Для встроенных символов mchar задать `module_pathname = '$libdir/mchar'`.
- В `crates/backend/commands/extension/src/control.rs` функции `get_extension_control_directories`, `staged_extension_dir`, `share_path` для `$system` ищут сначала рядом с бинарником в `share/extension`, затем в системном sharedir/extension. `read_extension_control_file` и `parse_extension_control_file` читают параметры. В том же каталоге `funcs.rs` → `fc_pg_available_extensions` перечисляет control. В `crates/bin/initdb/share/system_views.sql` представление `pg_available_extensions` сопоставляет результат функции с `pg_extension`.
- `crates/backend/commands/extension/src/create.rs`, `CreateExtension` → `CreateExtensionInternal` → `InsertExtensionTuple` записывает имя, схему и версию в `pg_extension`. В соседнем `script.rs`, `execute_extension_script` → `run_script_body` → `execute_sql_string` обрабатывают в том числе `MODULE_PATHNAME` и выполняют DDL. Членство объектов проверять через `pg_depend` с `deptype='e'` (`crates/backend/catalog/pg_depend/src/lib.rs`, `recordDependencyOnCurrentExtension`, `getExtensionOfObject`).

### К2. Встроенный модуль

`crates/backend/utils/fmgr/dfmgr/src/lib.rs`, `register_builtin_library`, `resolve_library`, `load_sql_callable_function` разрешают библиотеку и символ из реестра. Обычная PostgreSQL .so сюда не подключается. Образец — `crates/contrib/pgvector/src/lib.rs`, `lookup` и `init_seams`, а также `crates/contrib/pgvector/src/funcs.rs`, `fc_vector_recv`, `fc_vector_send`. Готовой реализации трёх расширений в `crates/contrib/` и регистрации в `crates/_support/seams_init/src/lib.rs` не найдено.

**Новые файлы по плану** — `crates/contrib/mchar/Cargo.toml`, `crates/contrib/mchar/src/lib.rs` (регистрация), `crates/contrib/mchar/src/funcs.rs` (функции обоих типов), `crates/contrib/mchar/extension/mchar.control` и `mchar--2.2.2.sql` рядом. Для новой ИБ использовать версию И. На диагностической копии З оставить установленную 2.3. Далее «модуль mchar» означает эти пути. Включить в workspace `Cargo.toml`, локальные связи `crates/_support/seams_init/Cargo.toml` и вызов в `crates/_support/seams_init/src/lib.rs::init_all_with_transport`. Использовать существующие средства проекта. Поставлять только собственный DDL для реализованных функций. Временный комплект пометить как неполный.

### К3. Тип, ввод и ограничение длины

- `crates/backend/commands/typecmds/src/lib.rs`, `DefineType`, `findTypeInputFunction`, `findTypeOutputFunction`, `findTypeTypmodFunction` разрешают INPUT/OUTPUT, RECEIVE/SEND и TYPMOD_IN/OUT. `crates/backend/catalog/pg_type/src/lib.rs`, `TypeShellMake`, `TypeCreate` — оболочка и запись типа с OID функций. Изменение RECEIVE/SEND существующего типа поддерживает `crates/backend/commands/typecmds/src/alter.rs::AlterType` с проверкой прав суперпользователя.
- `crates/backend/parser/parse_utilcmd/src/lib.rs`, `typenameTypeMod`, `typename_type_mod_src` разбирают `(n)`. `crates/backend/commands/functioncmds/src/cast_transform.rs::CreateCast` регистрирует приведение. В `crates/backend/parser/coerce/src/lib.rs` функции `coerce_type_typmod`, `find_typmod_coercion_function` ищут самоприведение через `pg_cast`. Без функции возможно только переобозначение типа. Успешный DDL ещё не доказывает проверку длины.
- З делегирует текстовый ввод и вывод `textin`, `textout` из `crates/backend/utils/adt/varlena/src/lib.rs`. В `crates/backend/utils/adt/varchar/src/lib.rs` — `varchartypmodin`, `anychar_typmodout`, `varchar`, `bpchar`. З берёт `varchartypmodin`, то есть `n + VARHDRSZ` (`anychar_typmodin`, 257–284), и самоприведение `varchar`. В И хранится непосредственно `n`. На копии З не менять трактовку уже записанного `atttypmod`. В новой ИБ вводить собственные typmod и приведения вместе. В И нет `COLLATABLE=true`, в З есть. Сверить `pg_type.typcollation` и `pg_attribute.atttypmod`.

**И, `mchar_io.c`.** `mchartypmod_in` (8055–8072) принимает одно число ≥ 1. `mchartypmod_out` (8077–8087) печатает `(n)` для положительного модификатора. Длина для ограничения — число кодовых точек по `u_countChar32`. У обоих типов `length` отбрасывает хвостовые U+0020 перед подсчётом (`mchar_proc.c` 9882–9912).

- `mchar_in`, `mchar` и `mvarchar_mchar` вызывают `mchar_strip` (8090–8112, 8116–8175, 8252–8269). Он обрезает до n через `U16_FWD_N`, запоминает ширину или −1 и убирает конечные U+0020. `mchar_out` восстанавливает пробелы до n. Явность приведения здесь не учитывается.
- `mvarchar_in/out` (8178–8214) сохраняют пробелы, при превышении заданной ширины на входе возникает ошибка. Самоприведение `mvarchar` (8217–8247) при переполнении обрезает только явный CAST, иначе выдаёт ошибку. `mchar_mvarchar` (8274–8302) сначала дополняет до ширины источника, затем вызывает `mvarchar_strip` с шириной назначения. В строке 8222 предел обхода задан числом кодовых точек, хотя макрос работает с единицами UTF-16. Э, `send.tsv:49,83,132,166` — явный CAST `😀😀x` к `mvarchar(2)` даёт `3dd800de3dd8` (текст `😀�`), к `mchar(2)` — две полные пары. При 254 начальных `a` и n=256 наблюдается тот же разрыв в mvarchar. INSERT длины n+1 в mvarchar(n) даёт XX000 даже с лишним пробелом (`cases.log:143–159`).

### К4. Параметры, результаты и кодировки

- `crates/backend/tcop/postgres/src/extended_query.rs`, `exec_parse_message`, `exec_bind_message` (строки 694–811). Для формата 0 вызываются `client_to_server_cstring` и функция INPUT, для 1 — RECEIVE по OID типа с массивом байтов в `StringInfo`. Передан typmod `-1`, весь буфер должен быть прочитан. Поэтому `(256)` нельзя зашивать в декодер. `crates/backend/utils/cache/lsyscache/src/typ.rs` — `getTypeInputInfo`, `getTypeBinaryInputInfo`, `getTypeOutputInfo`, `getTypeBinaryOutputInfo`.
- `crates/_support/types/fmgr/src/wire.rs`, `receive_function_call`, `send_function_call` — вызов с учётом NULL и получение bytea. `crates/backend/access/common/printtup/src/lib.rs`, `prepare_info`, `receive_slot` выбирают OUTPUT или SEND по формату результата и формируют DataRow.
- В З даже бинарная ветка идёт через `crates/backend/utils/adt/varlena/src/builtins.rs` (`fc_textrecv`, `fc_textsend`) и соседний `lib.rs` (`textrecv`, `textsend`). `crates/backend/libpq/pqformat/src/lib.rs::pq_getmsgtext` вызывает `pg_client_to_server` из `crates/backend/utils/mb/mbutils/src/lib.rs`, где `pg_any_to_server` проверяет даже совпадающие кодировки через `pg_verify_mbstr`. Это объясняет 22021 на искусственных байтах.
- В модуле mchar читать `pq_getmsgbytes`, возвращать байты через `pq_begintypsend`, `pq_sendbytes`, `pq_endtypsend` из того же `pqformat/src/lib.rs`. Для M1 оставить UTF-8 varlena З только для значений без потерь. Для `mchar(n)` при SEND нужна ширина, которой нет у обычного text. В новой ИБ сохранить её в значении вместе с данными, согласовать все функции К3–К7. На копии З ограничить первую проверку `mvarchar(256)` и строками без нужды в дополнении. Не менять физический формат под существующими строками.

**И, тело значения.** В памяти `MChar` содержит длину varlena и int32 typmod перед данными, `MVarChar` — только длину. Оба RECEIVE копируют весь остаток `len − cursor` через `pq_copymsgbytes` и вызывают соответствующий `*_strip`. Оба SEND передают `pq_sendbytes` ровно по два байта на UChar в **порядке байтов сервера**. На целевом linux/arm64 это UTF-16LE. `mchar_send` дописывает по `20 00` за каждую недостающую кодовую точку до n (`FillWhiteSpace`, `mchar_recode.c` 10317–10330). У `mvarchar_send` дополнения нет. Заголовок varlena, typmod, счётчик символов, BOM и завершающий NUL в тело не добавляются. Внутренний заголовок bytea остаётся на сервере (база `src/backend/libpq/pqformat.c` 326–354, `src/backend/access/common/printtup.c` 338–371).

**И, обрамление Bind.** Реализации с именем `pg_bind` в источнике не найдено. Сопоставление по базе `src/interfaces/libpq/fe-exec.c` → `PQsendQueryGuts` 1830–1880, `src/backend/tcop/postgres.c` → `exec_bind_message` 1827–1844, 1852–1879, 1922–1946 и `src/backend/utils/fmgr/fmgr.c` → `ReceiveFunctionCall` 1697–1705. Патч 27020–27047 меняет обработку прерываний, 30343–30357 — `PQcmdTuples`. При формате 1 libpq передаёт ровно `paramLengths[i]` байт без перекодировки. Внешняя длина int32 в сетевом порядке одинакова по смыслу в Bind и DataRow. Для `x` поле целиком — `00 00 00 02 78 00`, для пустой строки — `00 00 00 00`, для SQL NULL — `ff ff ff ff` без тела и вызова строгого кодека. В `probe/binary-io.pl:30–45` упаковка длины `N` совпадает, `"x\0"` уже даёт нужное тело, для `x` и `Привет` нужны явно заданные байты UTF-16LE. Фактический Bind параметра `$2` от платформы 2490 в источнике не найден.

**Граница совместимости.** В RECEIVE явной проверки чётности, парности суррогатов и запрета U+0000 в источнике не найдено. Макросы длины делят число байтов на размер UChar. На Э оба типа принимают `78` как пустую строку, отбрасывают последний байт в `780079`. Одиночный суррогат и внутренний U+0000 сохраняются в SEND, в тексте видны соответственно U+FFFD и только префикс до NUL (`cases.log:64–102,161–199`). Для Rust отдельно решить, воспроизводить ли потери на некорректном вводе.

### К5. Операторы, LIKE и старый синтаксис

- `crates/backend/commands/operatorcmds/src/lib.rs::DefineOperator` и `crates/backend/catalog/pg_operator/src/lib.rs::OperatorCreate` регистрируют перегрузки из SQL. `crates/backend/parser/gram_core/src/actions.rs::reduce_cold` (3971–4034) превращает LIKE и NOT LIKE в `~~` и `!~~`. Для ESCAPE правая часть становится вызовом `pg_catalog.like_escape` через `system_func_name`. В `crates/backend/parser/parse_expr/src/lib.rs` функции `transformExprRecurse`, `transformAExprOp` преобразуют оба операнда до `crates/backend/parser/parse_oper/src/lib.rs` (`make_op`, `oper`). Для функции путь идёт через `transformFuncCall` и `crates/backend/parser/parse_func/src/lib.rs::ParseFuncOrColumn`.
- Базовый LIKE реализовать в модуле mchar. Сравнить с `crates/backend/utils/adt/like/src/lib.rs` (`textlike`, `texticlike`, `like_escape_into`). В `crates/backend/optimizer/path/indxpath/src/lib.rs::get_index_clause_from_support` поддержка префикса зависит от известной функции и семейства. Не обещать оптимизацию `SUPPORT textlike_support` до доказательства правильности диапазонов.
- **Только при фактическом ESCAPE.** В П с литералами отсутствует `mvarchar ~~ text`. Сначала проверить достаточность узкой перегрузки в SQL для наблюдаемой пары, включая выбор оператора при `LIKE $1`. При двух явных mvarchar раньше падает сама `pg_catalog.like_escape(mvarchar,mvarchar)`. Если на Э такой запрос успешен и нужен, в `transformAExprOp` перед преобразованием правой части выбирать для этой формы LIKE функцию из схемы установленного mchar с проверкой принадлежности типов и функции расширению. Ориентиры — `crates/backend/commands/extension/src/lib.rs` (`get_extension_oid`, `get_extension_schema`) и К1. Доступность этих вызовов из crate парсера без цикла зависимостей нужно уточнить. Сохранить системный поиск для остальных типов. Одна функция в public не решает второй случай.
- `CREATE PROCEDURAL LANGUAGE 'plpgsql' HANDLER plpgsql_call_handler` — в П ошибка до исполнения, затем платформа продолжает. `crates/backend/parser/gram_core/build.rs::main` извлекает таблицы из соседнего `gram.c`. Указатель на правило — `crates/postgres-18.6-reference/src/backend/parser/gram.y`, `CreatePLangStmt` с `LANGUAGE name`. В `actions.rs::reduce_cold` правила 666–667 строят узлы, обработчик — `crates/backend/commands/proclang/src/lib.rs::CreateProceduralLanguage`. Не менять обработчик или грамматику для уже проходимого шага.

**И, `mchar_like.c`.** `MatchUChar` (8564–8672) обрабатывает `%`, `_` и обратную косую черту. `NextChar` шагает по символу через `U16_FWD_1`, `uchareq` сравнивает символы через `UCharCaseCompare`. Для простого `%фрагмент%` при длине текста или шаблона >100 единиц UChar есть отдельная ветка `u_strToLower(..., NULL)` и `u_strFindFirst` (8567–8599). `mvarchar_like` (8677–8688) передаёт всю строку. У `mchar_like` (8706–8793) `removeTrailingSpaces` может убрать пробельные символы ICU перед конечными масками. Если шаблон заканчивается пробельным символом, `%` или `_`, вызывается `addTrailingSpace`. При дополнении он возвращает typmod как длину буфера (8765), поэтому отдельно сверить символы вне BMP.

**И, ESCAPE.** В `gram.y` 25966–26037 для LIKE, ILIKE и их отрицаний используется неквалифицированный `like_escape` вместо `SystemFuncName`, аналогично для `similar_to_escape` у SIMILAR TO. Выбор зависит от типов и `search_path`. Перегрузка `like_escape(mvarchar,mvarchar)` вызывает `mvarchar_like_escape` → `do_like_escape` (8932–9016). Пустой ESCAPE удваивает обратные косые черты в шаблоне, один символ задаёт маркер, более одного даёт `ERRCODE_INVALID_ESCAPE_SEQUENCE`. Э, `cases.log:204–223` — при видимой public форма Р5 с литералами даёт 42883 (`mvarchar ~~ text`), с двумя явными mvarchar — true. При скрытой public обе дают 42883. Глобально менять поиск системных имён в форке для этого не нужно.

### К6. Индексы и сортировка

`crates/backend/commands/opclasscmds/src/lib.rs`, `DefineOpFamily`, `DefineOpClass`, `storeOperators` и `storeProcedures` связывают класс с `pg_amop` и `pg_amproc`. Выбор класса — `crates/backend/commands/indexcmds/src/define.rs::ResolveOpClass` и соседний `lib.rs::GetDefaultOpClass`. В `crates/backend/access/nbtree/nbtree/src/search.rs` функции `relation_order_procinfo` и `bt_compare` используют порядок B-tree, в соседнем `insert.rs` — `bt_check_unique`. Сортировка в `crates/backend/utils/sort/tuplesort/src/ssup.rs`, `prepare_sort_support_abbrev`, `comparator_for_opfamily`, `shim_cmp` позволяет использовать процедуру сравнения из семейства.

По И объявить `icase_ops`, стратегии 1–5 для `< <= = >= >` и функцию 1 для соответствующей пары типов. В M1 требуется класс по умолчанию для mvarchar. В M3 строить операторы и `<>` от одного порядка, для смешанных пар проверить оба направления. Равенство должно совпасть с нулём компаратора. Смену правил проверять на заново созданной ИБ, поскольку прежние ключи могут стать дубликатами.

### К7. Сравнение строк

Образец подключения — `crates/contrib/citext/src/builtins.rs` (`fc_citext_cmp`, `fc_citext_eq`, `fc_citext_hash`). В `crates/contrib/citext/src/lib.rs` приведение регистра в `lower`, `citextcmp`, `citext_eq` само по себе не доказывает совпадение с Э. В `crates/backend/utils/adt/pg_locale/src/lib.rs` проверить применимость `pg_newlocale_from_collation`, `pg_strncoll`, `pg_strnxfrm`, `pg_strlower`, `pg_strupper`. В соседних `icu.rs` и `icu_ffi.rs` есть `make_icu_collator` и `require_icu`. В `icu_ffi.rs:61–71,357–360` доступны `ucol_open` и `ucol_strcoll`, привязки `ucol_setStrength` в этом файле не найдено. Проверить настройку вторичного уровня при открытии и совпадение с И по Р5. Локаль БД `en_US.utf8` из П сама по себе порядок не задаёт.

**И, `mchar_recode.c`.** `createUObjs` (10228–10255) открывает два коллатора через `ucol_open("")`. Для обычного порядка `UCharCaseCompare` применяет `ucol_strcoll` с `UCOL_SECONDARY` (10333–10340), без различия регистра. Отдельный `UCharCompare` (10343–10350) для `case_ops` использует `UCOL_CASE_FIRST = UCOL_UPPER_FIRST`. Перед обоими сравнениями `lengthWithoutSpaceChar/VarChar` убирают только конечные U+0020 (`mchar_like.c` 8549, 8557–8561). Хеши (`mchar_proc.c` 10045–10067, `hash_uchar` 10353–10382) берут тот же срез и для непустой строки хешируют ключ `ucol_getSortKey` нечувствительного к регистру коллатора. Проверить на Э группы равенства, включая пустую строку.

### К8. Только для подтверждённых вызовов

- `==` для строк принадлежит mchar, для остальных типов — fulleq. Сначала SQL `CALLED ON NULL INPUT` с `IS NOT DISTINCT FROM`. Поддержку хеша проверять в `crates/backend/access/hash/hash/src/util.rs::hash_procinfo` и `crates/backend/executor/execexpr/src/compile.rs::exec_build_hash32_from_exprs` (строгость и NULL). При равенстве нужен одинаковый хеш. До проверки не заявлять `HASHES` и hash-класс.
- `fasttruncate(text)` в И — `VOLATILE STRICT`. Проверить права, вид отношения и `crates/backend/catalog/catalog_namespace/src/lib.rs:163` → `isTempNamespace`. Использовать `crates/backend/catalog/catalog_heap/src/truncate.rs:15–49` → `heap_truncate`, `heap_truncate_one_rel` с очисткой индексов и TOAST. Обычный `ExecuteTruncate` из `crates/backend/commands/tablecmds/src/truncate.rs` может восстановить строки при откате. Не выполнять SQL из аргумента и не очищать постоянную или чужую таблицу.

**И, `FULLEQ_FUNC`.** Два NULL дают true, один — false. В остальных случаях вызывается равенство типа с `DEFAULT_COLLATION_OID` в fulleq, для двух новых типов — их `*_icase_eq` в mchar. `fullhash_*` возвращает для NULL −2147483647, иначе вызывает хеш типа. Шаблон SQL объявляет `CALLED ON NULL INPUT`, `HASHES` и класс hash. Набор из 24 типов в `generate.sh` не включает `mchar` и `mvarchar`. В З хеш NULL равен 0 (П, строка 86).

**И, `fasttruncate`.** Разбор квалифицированного имени через `stringToQualifiedNameList`, захват `AccessExclusiveLock`, проверка `RELKIND_RELATION` и собственной временной схемы, затем `heap_truncate` (2845–2857). Очистка немедленная, ROLLBACK её не отменяет (`README.fasttrun` 2642–2647 и база `heap.c` 3661–3663). При `relpages > 0` или `reltuples > 0` после `table_close` вызывается `vacuum` с `VACOPT_ANALYZE` (2859–2892).

### Другие изменения ядра в И

- Для К5–К6 важна оптимизация LIKE. В `utils/adt/like_support.c` 27182–27333 функции `fillMCharOIDS` и `match_pattern_prefix` находят и вызывают `mchar_pattern_fixed_prefix` и `mchar_greaterstring` из `mchar_like.c` 8824–8930. В M1 достаточно корректного фильтра. В Р6 сравнить также LIKE с префиксом до включения оптимизации.
- Для К8 есть отдельные каталог и буферы временных таблиц в памяти (`access/heap/tempcat.c` 17323–17590, `storage/smgr/rd.c` 26668–26870). В `utils/misc/guc_tables.c` 28752–28771 `enable_temp_memory_catalog` и `enable_temp_rd_buffers` по умолчанию выключены. Вызов `heap_truncate` от их включения не зависит.
- Для составных B-tree добавлены `catalog/index.c::IndexTypeCreate` 18219–18246 и обработка типа индекса в `src/bin/pg_dump/pg_dump.c::selectDumpableType` 29199–29220. Планировщик меняет пути подзапросов и OR (`optimizer/path/allpaths.c` 20861, `appendorpath.c` 21521), многоколоночную статистику (`clausesel.c` 23308) и стоимость сортировки (`costsize.c` 24348). В `utils/adt/selfuncs.c` 28016–28029 пропускается расчёт по гистограммам без оператора порядка, в комментарии указан `==`. В `executor/nodeNestloop.c` 19883–19898 учитывается `guaranteed_empty`. Для К6–К8 сверять результаты Р6–Р7, различие стоимости плана само по себе не требует переноса.
- Ещё изменены алиасы JOIN (`parser/parse_relation.c::addRangeTableEntryForJoin` 26062–26124), число строк EXPLAIN (`tcop/pquery.c::PortalRun` 27052–27066), добавлены псевдотипы abstime и reltime (`src/include/catalog/pg_type.dat` 29482–29489), настройки initdb (§3) и модули `auto_dump`, `dbcopies_decoding`, `online_analyze`, `plantuner`, `pg_wait_sampling` (`contrib/Makefile` 10–62). Для M1 зависимость от них в П и Б не установлена.

## 3. Ведомость работ и регрессия

В таблице К — существующие точки из §2, Р — пробы ниже. Оценки включают проверку каждой строки. Зависимость от результата предыдущей пробы важнее номера этапа.

M1 снижается с 4–8 до **3,5–7 чел.-дней**. В 1.1 осталось 0,5–1 вместо 1–2 на сверку готовых примеров и проверку параметра 1С. Сборка эталона вне оценки, как и прежде предполагаются два готовых стенда. Для 1.2–1.4 по-прежнему по 1–2 дня на поставку, реализацию с регрессией и вход. M2 и M3 без сокращения. Доступ к коду не заменяет проверки CF, пограничных строк, индексов и клиента.

| № | Что сделать | Основание | Где | Проверка | Чел.-дни | Зависит от |
|---|---|---|---|---|---:|---|
| 1.1 | Вывести примеры SEND и RECEIVE из И, сверить на Э в обе стороны и проверить тип и формат `$2` клиента на синтетике | И, Б, срыв INSERT | К4, стенд `probe/binary-io.pl` | Р1, зафиксированы байты и SQLSTATE | 0,5–1 | И для тестов, Э и 2490 для сверки |
| 1.2 | Зарегистрировать один модуль, собрать минимальный собственный комплект DDL, доставить бинарник и share на изолированный стенд | П, пробы 3–4 и 10, И | К1–К2, модуль mchar, временные control З | Р2, функции разрешаются, три расширения видны | 1–2 | Доступ к тестовой поставке, параллельно 1.1 |
| 1.3 | Реализовать `mchar_recv`, `mchar_send`, `mvarchar_recv` и `mvarchar_send` по И, оставить типы раздельными | Б, И, З с `textrecv` | К2–К4, модуль mchar | Р1, INSERT с bytea и mvarchar, оба направления | 1–2 | 1.1, 1.2 |
| 1.4 | Связать новые функции с типами на диагностической копии и проверить именно `pgrust_ib2` на согласованном стенде | Б, Л | К3–К4, DDL модуля и клиент 1С | Р2, Р3, два входа | 1–2 | 1.3 |
| 2.1 | Воспроизвести создание ИБ и снять SQL загрузки, обновления, выгрузки малого CF на обеих системах | П, Б, цель M2, дальнейшей трассы нет | К1–К4, DDL модуля и стенд | Р2, Р4, первая разница в SQL или данных | 1–2 | M1, тестовый CF |
| 2.2 | Сверить и исправить выявленные различия длины, дополнения, текстового I/O и самоприведения | П, Config.FileName и `_Language mchar(2)`, Э | К3, модуль mchar | Р5, явный CAST и запись в колонку | 1–2 | 2.1 |
| 2.3 | Повторить полный цикл на чистых ИБ, сравнить метаданные после обратной загрузки | Б, цель M2 | К3–К4, сценарий стенда | Р4, протокол M2 | 1–2 | 2.2 и фактические блокеры |
| 3.1 | Воспроизвести порядок без учёта регистра, хвостовые пробелы, равенство и необходимые смешанные сравнения | Э, П, дефекты З | К6–К7, модуль mchar | Р5, матрица пар и групп | 3–5 | 2.2, эталон ICU |
| 3.2 | Реализовать поиск по шаблону mvarchar для нужных левых типов и отрицание | П, Params.FileName LIKE $1, Э | К5, модуль mchar | Р5, литералы и Bind | 1–2 | 3.1 |
| 3.3 | Связать B-tree с единым сравнением, проверить ключи и выборки | П, Config PRIMARY KEY, Э | К6, SQL модуля | Р6, UNIQUE и два подтверждённых плана | 1–2 | 3.1 |
| 3.4 | Проверить запись, изменение, поиск и порядок через 1С на свежей ИБ | Цель M3, Э | К4–К7, тестовая конфигурация | Р4–Р6, сверка с эталоном | 1–2 | M2, 3.2, 3.3 |

Дополнительные работы только при появлении соответствующего SQL в целевом сценарии. Если вызов возник в M1 или M2, выполнить нужную часть раньше и не учитывать её повторно в M3.

| № | Работа | Основание и условие | Где | Проверка | Чел.-дни | Зависит от |
|---|---|---|---|---|---:|---|
| A | Исправить только встреченную форму ESCAPE | П, две пробы psql с 42883, Э | К5, сначала DDL mchar | Р5, также обычный text | 1–2 | SQL 1С и ответ Э |
| B | Дополнить `==` для реально используемых типов, хеш только при необходимости | Э, в П вызовов нет | К8, будущий `crates/contrib/fulleq/extension/fulleq--2.0.sql` и control, для строк модуль mchar | Р7, NULL и JOIN | 1–2 | Сигнатуры, для строк 3.1 |
| C | Реализовать `fasttruncate` через `heap_truncate` и условный ANALYZE | И, в П вызовов нет | К8, будущий `crates/contrib/fasttrun/extension/fasttrun--2.0.sql` и control, нативная функция в `crates/contrib/fasttrun/src/funcs.rs` | Р7, остатки строк и откат | 1–3 | Наблюдаемый вызов и транзакция |
| D | Закрыть только встреченные строковые функции или приведения между типами | Э, в З есть упрощённые length, upper/lower, substr, конкатенация, min/max | К3, К7, модуль mchar | Р5 на извлечённом выражении | 1–2 | Воспроизводимая разница с Э |

Если нужны все четыре строки в указанном объёме, это ещё 4–9 чел.-дней, всего **16,5–33**.

### Эталон 1С в Docker arm64

Э собран и запущен через [Dockerfile и скрипт](1c-reference-oracle.md#как-повторить) напрямую с `--with-icu` и contrib. Ниже оставлен отдельный непроверенный рецепт сборки deb. В `targets/debian-12.11-aarch64-package/` есть два дерева с `debian/rules`, `control` и `changelog`. У `deb-common` версия `293.pgdg12+1`. В `deb-postgresql/debian/changelog:1–5` указаны `postgresql-18 (18.6-%BUILD_NUMBER%.1C)` и `%BUILD_DATE%`. Число 13 взято из имени ZIP. Получаемая подстановкой версия `18.6-13.1C` — ожидаемая, готового пакета здесь нет.

1. На arm64 использовать `docker build --platform linux/arm64 .` из отдельного контекста с базой `debian:bookworm`. В изолированную сборочную стадию скопировать только базу, патч и указанные два дерева. После проверки недоверенных файлов восстановить права исполнения у сборочных скриптов в копии (ZIP не сохранил Unix-режимы), включая `configure`, `debian/rules`, `debian/supported-versions`, `server/catversion` и файлы с `#!/usr/bin/dh-exec`. Исходное дерево оставить неизменным.
2. После `apt-get update` установить `build-essential dpkg-dev debhelper git` и в `deb-common` выполнить `apt-get build-dep ./`. В `deb-common` собрать `dpkg-buildpackage -us -uc -b` от непривилегированного пользователя. Установить локальные deb `postgresql-client-common`, `postgresql-common`, `postgresql-common-dev`. Последний поставляет `/usr/share/postgresql-common/server/postgresql.mk` для `deb-postgresql/debian/rules:5`. В нём включены ICU и сборка с установкой contrib (82, 196, 208).
3. Из корня рабочей копии `sources/postgresql-18.6` выполнить `git apply --check ../0001-1C_FULL.patch`, затем `git apply ../0001-1C_FULL.patch` один раз. В `debian/patches/series` этого патча нет. Проверить исполнимость `contrib/fulleq/generate.sh` (И 3033–3037). Перенести сюда `deb-postgresql/debian`, заменить в changelog оба маркера на `13` и дату сборки в формате `date -R`. Проверить `dpkg-parsechangelog -S Version`. Для сборки без JIT использовать `apt-get -Ppkg.postgresql.nollvm build-dep ./` и `dpkg-buildpackage -us -uc -b -Ppkg.postgresql.nollvm` (`control` 13, 23, 41, 47, 341). Проверить наложение остальных Debian-патчей при сборке.
4. В отдельном образе bookworm установить `locales` и локальные deb `postgresql-common`, `postgresql-client-common`, `libpq5`, `postgresql-client-18`, `postgresql-18` с зависимостями. Отключить автосоздание кластера через `create_main_cluster = false` в `/etc/postgresql-common/createcluster.conf` до установки сервера. Проверить наличие трёх .so и control/SQL (`postgresql-18.install` 20, 37). Под postgres с `/usr/lib/postgresql/18/bin` в PATH создать новый кластер `initdb --no-autoconfig -E UTF8 --locale=en_US.UTF-8 -D "$PGDATA"` после генерации локали. Запустить `pg_ctl -D "$PGDATA" -l "$PGDATA/server.log" start` в изолированном контейнере. Для сопоставимых условий отключена автоконфигурация 1С, которая может задать preload и `standard_conforming_strings=off` (`src/bin/initdb/autoconfig.c` 28972–29065, `initdb.c` 29109–29145). Согласовать параметры обеих сессий.
5. Выполнить `createdb oracle1c` и через `psql -X -v ON_ERROR_STOP=1 -d oracle1c` выполнить `CREATE EXTENSION mchar;` `CREATE EXTENSION fasttrun;` `CREATE EXTENSION fulleq;` и запросы Р2. Для Э и Rust запускать одинаковые Р1, Р5–Р7 на синтетических данных. Сохранять расхождения по каждому примеру и сверять клиентские сценарии Р3–Р4 на раздельных ИБ.

### Проверки и место тестов

Эталон поведения — Э с той же версией сервера приложений. На обеих сторонах записать версии сервера, расширений, локаль, кодировки, версию ICU, `search_path`, `standard_conforming_strings` и версию CF. Сравнивать имена типов, значения, байты и SQLSTATE. OID между разными базами могут отличаться.

SQL-регрессию положить в будущие `crates/contrib/mchar/sql/mchar.sql` и `crates/contrib/mchar/sql/mchar_btree.sql` по примеру `crates/contrib/pgvector/sql/vector_btree.sql`. Побайтовые примеры из И со сверкой на Э — тесты рядом с функциями в `crates/contrib/mchar/src/funcs.rs`. При выполнении B или C соответствующий SQL хранить рядом в `crates/contrib/fulleq/sql/` или `crates/contrib/fasttrun/sql/`. Проверки клиента, Perl и временные логи оставить на стенде. Сохранить только обезличенные контрольные значения и ожидаемые результаты. Новый тестовый сервис не нужен.

**Р1. Два направления независимо.** На эталоне с установленным расширением выполнить, например,

```sql
SELECT encode(mchar_send('x'::mchar), 'hex'),
       encode(mvarchar_send('Я'::mvarchar), 'hex'),
       encode(mvarchar_send('Привет'::mvarchar(256)), 'hex');
```

Повторить для NULL, пустой строки, ASCII, кириллицы, хвостового пробела и символа вне BMP. Ожидания для трёх выражений SELECT на Э — `7800`, `2f04`, `1f0440043804320435044204`. Добавить `mchar(3)` со значением `x` → `780020002000`, `mvarchar` со значением `😀` → `3dd800de`. Все пять значений подтверждены на Э (`cases.log:4–5`). В `probe/binary-io.pl` уже есть Parse/Bind/Execute/Sync. Текущая команда из корня стенда `docker exec -i 1c-pgrust-db perl - ib_mchar2 < probe/binary-io.pl` проверяет эхо UTF-8 заглушки, а `7800` только печатает. `psql` с `\bind` посылает текст.

Для приёмки подать известный текст с форматом параметра 0 и прочитать результат 1, затем подать байты из И с форматом 1 и прочитать текст 0. Повторить 1→1 и 0→0. Сверить длину и тело DataRow, NULL с длиной −1 отдельно от длины 0, поведение при нечётной длине, одиночном суррогате и U+0000 в середине значения (отдельно SEND и текстовый вывод). Воспроизвести двухпараметрический INSERT из Б на временной таблице тех же типов с последующим SELECT. Для самой 1С в изолированной тестовой сессии сверить OID из Parse или выведенный тип, формат и длину Bind, байты только известного синтетического параметра. Если формат 0 или выбран иной тип, вернуться к разбору параметров К4 до замены RECEIVE. Одно двоичное эхо допускает две взаимно компенсирующиеся ошибки.

**Р2. Поставка и каталоги.** В `pgrust/Dockerfile` стенда конечный CMD завершается с кодом 1. Для проверки использовать изолированную копию рабочего образа со штатным запуском и совместимыми бинарником и share форка. Проверить `SELECT version()` и `SHOW extension_control_path`. Не подключать новый сервер к единственному тому с прежними данными. `scripts/install-probe.sh` копирует шесть файлов З в `/usr/local/bin/share/extension`, отказывается перезаписывать чужое расширение и не обновляет установленные объекты. Для нового mchar не запускать его поверх поставки. На копии при неизменном хранении заменить реализации четырёх функций с прежними сигнатурами через `CREATE OR REPLACE FUNCTION` и проверить привязки после переподключения. При смене хранения или сравнения использовать свежую ИБ.

```sql
SELECT name, default_version, installed_version FROM pg_available_extensions
 WHERE name IN ('mchar','fasttrun','fulleq') ORDER BY 1;
SELECT extname, extversion, extnamespace::regnamespace FROM pg_extension ORDER BY 1;
SELECT t.typname, t.typinput::regproc, t.typoutput::regproc,
       t.typreceive::regproc, r.prosrc, t.typsend::regproc, s.prosrc,
       t.typmodin::regproc, t.typmodout::regproc, t.typcollation
  FROM pg_type t LEFT JOIN pg_proc r ON r.oid=t.typreceive
                 LEFT JOIN pg_proc s ON s.oid=t.typsend
 WHERE t.typname IN ('mchar','mvarchar') ORDER BY 1;
```

На чистой БД выполнить три `CREATE EXTENSION IF NOT EXISTS` в порядке П и повторить запросы. Для исходного комплекта З есть `docker exec -i 1c-pgrust-db psql -X -w -U postgres -d mchar_smoke < probe/smoke.sql`. Этот скрипт создаёт и удаляет расширения, требует hash-классы и специально проверяет отсутствие очистки. Применять только на пустой диагностической БД с З. Для минимальной поставки повторить DDL и SELECT A–C из П и `scripts/probe-ib.sh <свободное_имя_БД>` на изолированном стенде. Сверить с П количество таблиц, действительных индексов, строк Params и DBSchema до загрузки CF.

**Р3. Вход.** На Mac открыть `/opt/1cv8/8.3.27.2490/1cv8s.app/Contents/MacOS/1cv8s`, выбрать `pgrust_ib2` и «Конфигуратор». Проверить фактическую версию процесса. Для повторения Б запустить клиент напрямую из отдельного временного каталога с коротким путём.

```sh
/opt/1cv8/8.3.27.2490/1cv8 DESIGNER '/S192.168.2.139:1541\pgrust_ib2' \
  /DisableStartupDialogs /DisableStartupMessages /Out out.log /DumpResult result.txt /DumpDBCfg test.cf
```

Сопоставить время, имя ИБ и сессию ТЖ с журналом БД. Выгрузка служит дополнительной диагностикой. Успех M1 требует подтверждения окна, а ошибка уже после входа при выгрузке относится к M2.

**Р4. Конфигурация.** На обеих СУБД создать **отдельные** ИБ. Взять один CF со справочником и фиксированной и переменной строками. Тем же бинарником выполнить по одному действию на процесс, с отдельными `/Out` и `/DumpResult`. Ниже `IB` — адрес новой тестовой ИБ вида `сервер:1541\имя`.

```sh
client=/opt/1cv8/8.3.27.2490/1cv8
"$client" DESIGNER "/S${IB:?}" /LoadCfg input.cf /Out load.log /DumpResult load.txt
"$client" DESIGNER "/S${IB:?}" /UpdateDBCfg /Out update.log /DumpResult update.txt
"$client" DESIGNER "/S${IB:?}" /DumpDBCfg output.cf /Out dump.log /DumpResult dump.txt
```

После каждой команды проверить код выхода и сообщения, при ошибке остановить серию. Повторить загрузку и обновление с `output.cf` на второй чистой ИБ. Сравнить состав метаданных, типы и длины реквизитов и фактическую схему. Побайтовое равенство CF не требуется. Для M3 ввести элементы из Р5, изменить один, повторно открыть список, проверить поиск и сортировку по тем же значениям.

**Р5. Корпус строк.** Запустить одинаковый SQL на обеих системах через `psql -X -v ON_ERROR_STOP=1 -d "$DB" -f crates/contrib/mchar/sql/mchar.sql`. Для ожидаемых отказов отдельно фиксировать SQLSTATE. Сравнить четыре пары типов, в том числе смешанные в обоих направлениях. Минимальный набор — NULL, пустая строка, пробел, `x`/ `x `/ `x  `, `a`/ `A`, `Я`/ `я`, `е`/ `ё`/ `Ё`, `😀`. Для n=2 и 256 взять длины n−1, n и n+1, отдельно лишний пробел, символ вне BMP и mvarchar без ограничения. Сверить вывод, `length` при использовании, шесть сравнений, знак cmp, GROUP BY, LIKE с `%`, `_`, привязанным шаблоном и NOT LIKE. Сверить `😀😀x` при n=2 и дополнение `😀` до n=2, табуляцию и NBSP в конце, `x %` для обоих типов, `%строка%` при длинах 100 и 101 единица UTF-16. В П отдельно проверяли две формы ESCAPE.

```sql
SELECT 'a'::mvarchar LIKE 'a%' ESCAPE '!';
SELECT 'a'::mvarchar LIKE 'a%'::mvarchar ESCAPE '!'::mvarchar;
```

При выполнении A добавить литеральный `%` в `'a!%'`, шаблон с параметром и контроль обычного text. Если на Э та же ошибка для синтетической формы, не объявлять её дефектом форка.

**Р6. Индексы и сортировка.** В `mchar_btree.sql` вставить корпус с уникальным числовым id. Сравнить `ORDER BY v, id` и обратное направление с явным NULLS FIRST/LAST, равенство и диапазоны. Сначала без индекса, затем с B-tree `(v,id)`. Подтвердить Seq Scan и индексный путь через `EXPLAIN (ANALYZE, COSTS OFF)`. Допустим локальный `SET LOCAL enable_seqscan=off` внутри транзакции, сам флаг план не доказывает. Сравнить строки и порядок между планами и с Э. Отдельно повторить ключ Config `PRIMARY KEY (FileName,PartNo)`, вставляя пары из одной группы равенства при совпадающем и разном PartNo. Проверить конфликт и SQLSTATE. Равные строки упорядочивать по id, чтобы не принять произвольный порядок связок за расхождение.

**Р7. По факту использования.** Для `==` сравнить матрицу обоих NULL, одного NULL с каждой стороны, равных и разных значений, затем набор строк JOIN с повторами и NULL, при наличии хеша — с Hash Join и без него. Для fasttruncate до BEGIN заполнить свою временную таблицу с индексом и `ON COMMIT PRESERVE ROWS`, вызвать функцию, проверить, что сразу после вызова и после ROLLBACK осталось 0 строк, статистику после предварительного ANALYZE, повторное использование таблицы и сохранность одноимённой постоянной таблицы.

## 4. Что оставить заглушкой, что реализовать

| Область | Допустимо временно на стенде | Что обязательно для рабочего сценария |
|---|---|---|
| Установка | В П достаточно control и SQL с комментарием для fasttrun и fulleq. | Реальные `CREATE EXTENSION` и каталоги для всех трёх. Не выдавать номер версии за полную реализацию. |
| mchar и mvarchar | До проверки прикладных данных — функции text/varchar из З, если значение представимо без потерь. | Уже для пустой ИБ нужны типы, typmod, рабочие сравнения, B-tree mvarchar и LIKE. Для бинарного входа нужны настоящие функции в Rust по К4. К M3 обязательны проверенные длина, пробелы, регистр, поиск и индексный порядок. |
| fulleq | З покрывает пять нестроковых типов и отдельно две строки в mchar. При отсутствии вызовов допустимо не объявлять функции. | При вызове нужна правильная обработка NULL. SQL достаточен, если результаты и используемые планы совпадают с Э. |
| fasttrun | NOTICE без удаления допустим только в изолированной пробе самой заглушки. | При первом вызове в рабочем сценарии нужна настоящая очистка. До неё остановить приёмку, иначе в следующем запросе останутся старые строки. |

Обязательная нативная часть размещается в статически подключаемом contrib. Изменения общих модулей ядра пока не обоснованы. Исключение возможно для подтверждённой типизированной формы ESCAPE из К5.

## 5. Следующий барьер и порядок

1. Использовать проверенные на Э примеры К4 и по Р1 проверить Bind 2490. Если `$2` действительно двоичный `mvarchar`, реализовать в К2 четыре функции по И, повторить Б и Р3. Если тип или формат другой, проследить выбор ветки `exec_bind_message` и место преобразования. При новом отказе зафиксировать первый SQL, типы, форматы и SQLSTATE в этой же сессии.
2. **Конкретный следующий отказ после INSERT неизвестен.** Проверить обратную передачу строк при чтении, поскольку З использует также `textsend`. Следующий риск для корректности — поиск служебных имён. В П уже есть `Params WHERE FileName LIKE $1` и обновление по `FileName = 'DBNames.New'`, а З различает регистр и хвостовые пробелы в контрольных парах. Результат может быть неверным без исключения.
3. ESCAPE подтверждён только ручными пробами psql. В трассе создания не было `==` и `fasttruncate`. Синтаксическую ошибку с 'plpgsql' платформа пережила. Оснований ставить эти задачи раньше Р1–Р3 нет.

## 6. Риски и вопросы к пользователю

| Вопрос | Варианты и последствия | Рекомендация |
|---|---|---|
| Какую версию принимаем? | Один build даёт повторяемый сценарий. Вся ветка 8.3 требует нескольких пар клиент/сервер и отдельных трасс. | Начать с 8.3.27.2490 на обеих сторонах. |
| Какие уведомления нужны при переносе кода в Rust? | Базовый `COPYRIGHT:8–11` требует сохранить уведомления и условия в копиях. В `deb-postgresql/debian/copyright:7–10` для `Files: *` указана PostgreSQL License. Отдельных условий для `mchar`, `fulleq`, `fasttrun` в патче не найдено. | Описывать поведение тестами и писать собственный Rust и DDL. При прямом переводе фрагментов проверить применимость этих условий к конкретным файлам. |
| Насколько важна совместимость с upstream? | Изменение общей грамматики расширяет затронутый SQL и усложняет обновление форка. | Изолировать изменения в contrib, общий анализатор трогать только по воспроизводимому расхождению с Э. |
| Нужны ли полные fasttrun и fulleq? | Деклараций хватило пустой ИБ. Реальные вызовы могут оставить строки или изменить JOIN. | Для диагностики оставить минимум, для прикладной приёмки требовать Р7 по каждому используемому контракту. |
| Что делать с существующей ИБ и индексами? | Замена I/O возможна на копии при прежнем хранении. Изменение порядка рискует нарушить уникальность. | Сохранить исходные данные, M1 провести на согласованном стенде с ИБ `pgrust_ib2` после проверки на копии. Для M2 и M3 создать новые ИБ. Миграция данных требует отдельной задачи. |
| Какая конфигурация и кто принимает? | Малый CF проверяет механизм. Типовая конфигурация может добавить новые операции и изменить оценку. | Владелец стенда подтверждает сборку и окно M1, специалист 1С выбирает CF, подтверждает метаданные M2 и результаты M3 вместе с разработчиком СУБД. Конкретные ответственные и CF пока не определены. |

## 7. Оверинжиниринг

Минимум для M1 — байты по И со сверкой на Э, четыре функции одного модуля и проверка входа с действующим набором SQL. Пункты ниже исключены из базового плана.

| Оценка | Что удалить или заменить | Что теряем |
|---|---|---|
| MAJOR OVERENG | Убрать общий режим UTF-16, автоопределение кодировки и новый API протокола. Использовать RECEIVE/SEND типов. | Поддержку иных неподтверждённых форматов. |
| MAJOR OVERENG | Убрать загрузчик C ABI, перенос всех функций deb, миграций и классов. Сохранить подмножество DDL с реализованными символами. | Взаимозаменяемость с полным набором сторонних расширений. |
| MAJOR OVERENG | Убрать глобальное изменение поиска системных функций и поддержку кавычек для LANGUAGE из M1. | Остаются неиспользуемые формы ESCAPE и сообщение при создании ИБ. |
| MAJOR OVERENG | Убрать новый индексный метод, префиксную оптимизацию LIKE, неподтверждённые hash-классы и отдельный набор бенчмарков. | Возможную скорость поиска на больших объёмах. Корректность проверяет Р6. |
| MAJOR OVERENG | Убрать отдельный оркестратор стенда и матрицу всех версий платформы. Повторить существующие пробы с согласованным CF. | Автоматический охват других сборок и конфигураций. |

За рамками — полная совместимость PostgreSQL, промышленная аттестация, перенос существующих баз, репликация, настройка лицензий и поддержка всех сценариев 1С.

## 8. Изменённые файлы

Обновлён `docs/1c-support-plan.md`. В `.gitignore` добавлена строка `.vendor/` для локального дерева исходников. Код, зависимости и соседний репозиторий не изменялись. Отдельно добавлены `scripts/1c-reference/{Dockerfile,run.py}` и `docs/1c-reference-oracle.md`, собран Э и выполнены SQL-пробы. Стенд 1С и его кластер не изменялись.
