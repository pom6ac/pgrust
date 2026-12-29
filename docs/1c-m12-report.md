# M12. INSERT с двумя JOIN и измерение прогона YAxUnit

29 декабря 2026 года. Время в UTC. Метки клиента в журнале YAxUnit опережают UTC на три часа.

**D1108 устранён, M12 установлен на pgrust-m5.** YAXUNIT 25.12 выполняет тесты. На одинаковой выборке из 173 случаев M11 и M12 дали 160 прошедших, 11 падений из-за ожидания UTC+3 и два пропуска. Полный профиль продвинулся со 173 до 443 подтверждённых завершений из 2 822 и прервался на D2129. Отдельно получен отчёт по 443 случаям — 430 прошли, 11 упали, 2 пропущены.

## Как проверялся запуск

В `ib_m5` запрос `SELECT extname, extversion FROM pg_extension` вернул plpgsql 1.0, mchar 2.2.2, fasttrun 2.0 и fulleq 2.0. Список расширений **1С** хранится отдельно. В `_ExtensionsInfo` четыре записи — InfostartToolkitPROF, OZON_HotFix, YAXUNIT, TestAPI. В `_ExtensionsInfoNGS` записей нет.

Для YAXUNIT из байтов 5–24 поля `_ExtensionZippedInfo` получено имя индекса ConfigCAS. После распаковки raw DEFLATE в нём 989 записей. По UUID из соседнего проекта `bozon-mkk/bozon.YAXUNIT/src` проверены тела модулей в ConfigCAS. В модуле приложения есть `&После("ПриНачалеРаботыСистемы")` и вызов `ЮТИсполнительСлужебныйКлиент.ВыполнитьМодульноеТестирование()`. В ЮТПараметрыЗапускаСлужебный есть `RunUnitTests`, в исполнителе есть обработчики загрузки параметров и сохранения кода возврата. В индексе нашлись тела 141 модуля с префиксом ОМ_ из локальных исходников. Это число не измеряет количество тестов.

[В инструкции CI](cicd-unit-tests.md) показан пример с logging.file. В фактическом `../bozon-mkk/tools/unitSettings.json` заданы только `logging.level=info` и `logging.console=true`. Включено закрытие клиента, фильтры по расширению YAXUNIT и тегу unit. Отчёты jUnit и allure пишутся в `out\unit.xml` и `out\allure`, exitCode в `out\unitStatus.log`. Временные копии профиля в `/tmp/m12.KG9Qww/<прогон>` получили абсолютные пути с прямыми слешами и дополнительное поле `logging.file` с абсолютным путём к **отдельному** `out/yax.log`. Перед каждым запуском создавался новый каталог с пустым out/allure. Рабочим каталогом клиента служил каталог с копией профиля. Команда запуска была такой

```sh
/opt/1cv8/8.3.27.2490/1cv8c ENTERPRISE \
  /IBConnectionString 'Srvr="192.168.2.139:1541";Ref="pgrust_m5";' \
  /NАдминистратор /DisableStartupDialogs /DisableStartupMessages \
  /AllowExecuteScheduledJobs -Off /UseHwLicenses- \
  /C "RunUnitTests=$PWD/unitSettings.json" /Out "$PWD/out/unit.log" /DumpResult "$PWD/out/result.rc"
```

Контрольный запуск M11 в 08:59:01–09:00:40 дал код процесса 0. В unit.log одно сообщение «Невосстановимая ошибка. Работа будет прекращена», строк [err] нет. В yax.log есть версия движка YAXUNIT 25.12, 173 события начала теста, 173 завершения с непрерывной нумерацией от 1, две строки [ERR]. Выдержки из `m11/out/yax.log`

```text
09:00:09.451 [Сервер][INF]: 6% (173/2 822) Завершен тест ...
12:00:09.520 [Клиент][INF]: Запуск тестов модуля `YAXUNIT.ОМ_бмккIDMLDAP`
12:00:39.486 [Клиент][ERR]: ПрогонТестов:
0A000: ERROR: gravity: refused ... (D1108) (node 5)
12:00:39.592 [Клиент][ERR]: Невосстановимая ошибка. Работа будет прекращена.
```

В тот же момент в PostgreSQL зарегистрирован D1108, PID 1130, 09:00:39.302. В `ЮТИсполнительСлужебныйКлиент/Module.bsl:30–46,348–392,509–553` сохранение отчёта и кода возврата идёт после цикла по модулям. Обрыв внутри цикла объясняет отсутствие обоих файлов и пустой Allure. В `ЮТЛогированиеСлужебный/Module.bsl:218–226` счётчик увеличивается после каждого теста без проверки успеха. Для прерванного запуска это нижняя граница завершений, поскольку при падении серверного вызова журнал текущего модуля может не попасть на клиент. По одному этому счётчику нельзя назначить каждому тесту статус passed.

## Условие D1108

На отдельном кластере M11 [запрос из M11](1c-m11-report.md#следующий-отказ) и [новая минимальная регрессия](../crates/contrib/mchar/sql/mvarchar_material_join.sql) дали 0A000, D1108, node 5. В обоих планах под правым Materialize верхнего Nested Loop находится второй Nested Loop. Во втором случае малые оценки для b и c получены через ANALYZE, на время транзакции отключены merge и hash join. В первом настройки штатные, у внутреннего цикла Index Scan и Seq Scan. Номер узла относится к плану.

В [fill_form](../crates/gravity/lowerv4/src/lifetime/material.rs#L91) построчное чтение одного сканирования с фильтрами и проекциями отвергает внутреннее соединение. Для предварительного заполнения по [calm_fill](../crates/gravity/lowerv4/src/effects/visible/material.rs#L82) нужны неизменность при повторе, отсутствие ошибок и VOLATILE. Вложенное равенство mvarchar исполняет функцию LANGUAGE C из расширения. В M11 [quiet_call](../crates/gravity/decompose/src/effects/read.rs#L317) не признавал её безопасной по ошибкам. [Обход F5](../crates/gravity/decompose/src/rerun.rs#L503) снимал raise_free. Другие варианты заполнения не принимали этот план, в частности [licensed_arm и unchecked_arm](../crates/gravity/lowerv4/src/rerun/spool/form.rs#L103) исключают пользовательский код. Сама проверка D1108 сохранена.

В M12 [каталог](../crates/gravity/hosts/src/facts.rs#L525) отвечает на [запрос о реализации](../crates/gravity/decompose/src/catalog/mod.rs#L962) по probin и prosrc для обычной скалярной функции C без SECURITY DEFINER и SET с двумя аргументами одного типа переменной длины (typlen = −1, передача по ссылке) и результатом boolean. При ошибке чтения или отсутствии сведений ответ отрицательный. В effects разрешён только IMMUTABLE STRICT вызов `$libdir/mchar` → `mvarchar_icase_eq`. [Реализация](../crates/contrib/mchar/src/funcs.rs#L234) сравнивает строки с удалением концевых пробелов и приведением регистра, заменяет одиночные суррогаты, не отвергает значения по содержимому. Проверка не привязана к OID и SQL-имени. Признаки пользовательского кода, параллелизма и правила выбора ключей сохранены. Изменение общей оценки ошибок действует и в других планах с этой реализацией.

## Первый завершённый прогон и 11 падений

В 09:03:52–09:06:03 на M11 отдельно запущены десять модулей, для которых в аварийном прогоне уже есть строка «Завершен модуль». К прежним фильтрам добавлен `filter.modules` со следующими именами

```text
бмккТестыНаПодсистемы
ОБТ_ТехническиеТесты
Обр_бмккМиграцияДанных
ОМ_Facade1CФайловыеШары
ОМ_бмккDatabusВзаимодействиеСШинойАутБокс
ОМ_бмккDatabusВзаимодействиеСШинойИнБокс
ОМ_бмккDatabusИдентификаторыКлиентовТопиков
ОМ_бмккFacade1C
ОМ_бмккFacade1CIDM
ОМ_бмккFacade1CТранзит
```

В `m11-subset/out` получены unitStatus.log = 1, unit.xml и 174 файла Allure, включая 173 результата. Код клиента 0, строк [err] в каждом логе 0. JUnit и Allure совпали — **173 случая, 160 passed, 11 failed, 2 skipped**, ошибок типа error в JUnit нет. Это результат повторного запуска выборки. Переносить статусы на оборванный полный прогон нельзя.

Все 11 — серверные проверки значений в 1С. В каждой записи JUnit `failure/expected` содержит `2026-02-01T03:26:16`, `failure/actual` содержит `2026-02-01T00:26:16`. В Allure указан контекст «Сервер». Тексты трёх тестовых модулей из `bozon-mkk/bozon.YAXUNIT/src/CommonModules/<модуль>/Module.bsl` найдены в соответствующих распакованных записях ConfigCAS после нормализации переводов строк. Ниже номера строк входного JSON, подмены ОтправитьHTTPЗапрос, ожидаемой даты и начала проверки из стека JUnit.

| № | Модуль и тест | Строки | Поле и причина |
|---|---|---|---|
| 1 | ОМ_Facade1CФайловыеШары.СписокФайловSMB_v2 | 80, 103, 118, 126 | modificationDate, сдвиг −3 ч |
| 2 | ОМ_Facade1CФайловыеШары.ПоискФайловSMB_v2 | 228, 251, 266, 274 | modificationDate, сдвиг −3 ч |
| 3 | ОМ_Facade1CФайловыеШары.SHARE_21_СписокФайловSMB_v2_SizeПустаяСтрока | 1410, 1423, 1438, 1446 | modificationDate, сдвиг −3 ч |
| 4 | ОМ_Facade1CФайловыеШары.СписокФайловSFTP_v2 | 451, 474, 489, 497 | modificationDate, сдвиг −3 ч |
| 5 | ОМ_Facade1CФайловыеШары.ПоискФайловSFTP_v2 | 526, 549, 564, 572 | modificationDate, сдвиг −3 ч |
| 6 | ОМ_бмккFacade1C.СписокФайлов, Истина | 83, 109, 124, 132 | modificationDate, сдвиг −3 ч |
| 7 | ОМ_бмккFacade1C.СписокФайлов, Ложь | 83, 109, 124, 132 | modificationDate, сдвиг −3 ч |
| 8 | ОМ_бмккFacade1C.ПоискФайлов, Истина | 239, 265, 280, 288 | modificationDate, сдвиг −3 ч |
| 9 | ОМ_бмккFacade1C.ПоискФайлов, Ложь | 239, 265, 280, 288 | modificationDate, сдвиг −3 ч |
| 10 | ОМ_бмккFacade1C.F1C_11_СписокФайлов_SizeПустаяСтрока | 791, 803, 818, 826 | modificationDate, сдвиг −3 ч |
| 11 | ОМ_бмккFacade1CТранзит.ТранзитИдентификаторыБанковскихВыписок | 235, 248, 276, 278 | createDateTime, сдвиг −3 ч |

Параметры для строк 6–9 приведены по регистрации обоих вариантов в ОМ_бмккFacade1C:10–17. JUnit не различает их в classname. В каждом случае тест задаёт `2026-02-01T00:26:15.967Z` в теле имитации HTTP-ответа. В `bozon/src/CommonModules` модули бмккFacade1CФайловыеШары:470–475, бмккFacade1C:428–433 и бмккFacade1CТранзит:391–402 передают имена полей дат в бозонКоннекторHTTP.КакJson. Там на строках 653–656, 1000–1023 и 3170–3185 вызывается ПрочитатьJSON с ISO и без функции восстановления. Поля дат берутся из JSON, SQL в этом преобразовании нет.

Для всех 11 случаев причина расхождения — ожидание UTC+3 при фактическом результате в UTC. Это зависимость тестов от обработки часового пояса в 1С, признаков отсутствия бизнес-данных или ошибки СУБД нет. Точный источник настройки времени внутри 1С отдельно не менялся и не проверялся. Нужна проверка часового пояса на отдельном стенде 1С или явный выбор зоны в контракте и тестах. Контрольный запрос на M11 в ib_m5, изолированном M12 и на 5455 вернул `2026-02-01 00:26:16|2026-02-01 03:26:16`. Это иллюстрация двух вариантов преобразования, в тестах такой SQL не выполнялся.

```sql
SELECT v AT TIME ZONE 'UTC', v AT TIME ZONE 'Europe/Moscow'
FROM (VALUES ('2026-02-01T00:26:15.967Z'::timestamptz(0))) AS t(v);
```

## Статические проверки

`git diff --check` прошёл. В первой редакции два замечания RV указывали на принятие решения за пределами effects. В конечной редакции `python3 -B crates/gravity/lint/rules/run.py --root "$PWD" --base HEAD` завершился с кодом 1. **0 замечаний в правке M12, 22 унаследованы**. Все восемь файлов ниже без отличий от HEAD, набор правил соответствует M10.

| Правило | Файл относительно crates | Количество |
|---|---|---:|
| C8 | gravity/exec/src/ops/scan/pgrc/verdicts.rs | 4 |
| C8 | gravity/hosts/src/ops/scan/pgrc/cond_cache.rs | 1 |
| C8 | gravity/hosts/src/ops/scan/pgrc/granule_source.rs | 6 |
| R1 и RA | gravity/lowerv4/src/ops/subplan/hashed.rs | 2 + 2 |
| RV | gravity/lowerv4/src/ops/hashjoin/probe_calls.rs | 1 |
| RS | gravity/lowerv4/src/ops/sort/sort_noproc.rs | 1 |
| RT | backend/access/pgrcolumnar/pgrc_codec/src/intpre.rs | 1 |
| RT | gravity/exec/src/runner/execute.rs | 4 |

## Сборка и SQL

Обе сборки arm64 в foreground по [Dockerfile M4](../scripts/1c-m4/Dockerfile). Поверх базового образа добавлена ru_RU.utf8 через localedef с возвратом к USER nobody. Первая версия проверена только в изоляции. Окончательная собиралась с 09:15:30 до 09:27:46, Cargo 11 мин 50 с. Временные кластеры работали с `--network none` без рабочих томов. Эталон — PostgreSQL 18.6, oracle1c, роль probe, host.docker.internal:5455 из pgrust-1c-ref.

- `psql -XqAt -v ON_ERROR_STOP=1` и cmp подтвердили совпадение всех 96 строк девяти файлов mchar/sql и fulleq/sql. Из них 92 прежних. Новая регрессия дала A, a, x, x с совпадениями по регистронезависимому равенству, повторными чтениями и исключением NULL. На M12 и 5455 EXPLAIN показывает Nested Loop → Materialize → Nested Loop.
- Отдельно совпала строка полного INSERT из M11 с синтетическими данными — `\x78|\x79|\x7a|A|B|\x6b|c`. На M12 сохранилась прежняя форма плана. Проверка двух часовых поясов на M12 тоже совпала.
- Только в изоляции перед INSERT в минимальной регрессии по одному менялись свойства mvarchar_icase_eq через ALTER FUNCTION внутри транзакции. При SET search_path = public, SECURITY DEFINER, STABLE или CALLED ON NULL INPUT каждый раз вернулся D1108 node 5. После отката всех проб штатная функция снова дала четыре строки.
- Полный workspace и Rust-тесты в M12 не запускались.

## Установка и откат

Проверено отсутствие других клиентских подключений в pg_stat_activity по всему кластеру. В 09:28:11.333 получен fast shutdown, в 09:28:11.470 checkpoint complete, в 09:28:11.539 database system is shut down, exited 0. Прежний контейнер сохранён остановленным, новый на том же томе готов в 09:28:14.128. Хеш postgres совпал с изолированной проверкой. SELECT 1 успешно выполнен в ib_m5 и ib_m5_en. DDL в рабочих базах не применялся.

```sh
docker stop --signal SIGINT --timeout -1 pgrust-m5
# Проверить журнал и exited 0 до переименования.
docker rename pgrust-m5 pgrust-m5-before-m12
docker run -d --name pgrust-m5 --network 1c-pgrust_default --ulimit stack=67108864:67108864 -v pgrust-m5-data:/data --restart unless-stopped pgrust-dev:m12
```

| Контейнер | Образ | SHA-256 postgres |
|---|---|---|
| d71ca2e488ba, pgrust-m5-before-m12 | pgrust-dev:m11, d157028570af | `92799406dfa6340562ff30a8d7fbbb3cef50a2a6b1420ad23b2760d07074b8c7` |
| 8e3fe6608863, pgrust-m5 | pgrust-dev:m12, a74001046369 | `c5aa821a2e6197f4568d5d0db7fb5c26d47e72f2309a5b1828bfd80f35224d2b` |

Для отката после окончания клиентских прогонов и проверки отсутствия подключений остановить M12 тем же SIGINT, подтвердить штатное завершение, переименовать его в pgrust-m5-m12-stopped. Затем вернуть pgrust-m5-before-m12 имя pgrust-m5 и запустить. Проверить хеш M11 и обе базы. Оба контейнера используют один том, одновременный запуск недопустим. Резерв контейнера не восстанавливает содержимое тома. Откат не выполнялся.

## Повтор YAxUnit на M12

Прогон тех же десяти модулей занял 76 секунд, 09:28:23–09:29:39. В `m12-subset/out` получены unit.xml, unitStatus.log и 174 файла Allure. Сравнение JUnit по classname и name с учётом повторов показало одинаковый состав тестов на M11 и M12. У всех падений совпали имена, число экземпляров, expected и actual. Пропуски тоже те же. Распределение статусов в 173 файлах *result.json совпало с JUnit на каждой версии.

| Выборка | Всего | Прошли | Упали | Пропущены | unitStatus.log | [err] в unit.log / yax.log |
|---|---:|---:|---:|---:|---:|---:|
| M11 | 173 | 160 | 11 | 2 | 1 | 0 / 0 |
| M12 | 173 | 160 | 11 | 2 | 1 | 0 / 0 |

Чтобы проверить прогон в отсутствие итогового отчёта, нужно считать в отдельном yax.log строки вида `(число/всего) Завершен тест` и сверять последовательность. В числах возможны неразрывные пробелы. После штатного окончания число случаев берётся из testcase в JUnit. Для каждого учитывается дочерний failure, error или skipped, остальные считаются passed. Нулевой код клиента и отсутствие [err] недостаточны.

### Полный профиль YAXUNIT, тег unit

В 09:29:54–09:33:00 (185,9 с) в `m12/out/yax.log` записано **443 начала и 443 завершения из 2 822** с непрерывной нумерацией. На M11 было 173, разница 270. В 09:31:59.323 сервер сообщил о завершении ОМ_бмккIDMLDAP. В журнале PostgreSQL есть четыре совпадения с INSERT M11 после замены номеров временных таблиц и строковых литералов, без учёта регистра, пробелов и завершающей точки с запятой. PID 1074 в 09:31:48.303, .512 и .663 вставлял в tt93 из tt92 и tt76, PID 1072 в 09:31:58.285 вставлял в tt97 из tt96 и tt93. В обоих случаях третья таблица _Reference4936. Номер tt70 при новом запуске относился к другим операциям. Для клиентской сессии план не снимался.

Перед запуском не было других подключений. Только на время этого прогона выполнены `ALTER DATABASE ib_m5 SET log_statement = 'mod'` и в 09:33:00 `ALTER DATABASE ib_m5 RESET log_statement`. Значения проверены в новых соединениях. Сразу после RESET ещё оставалось пять подключений, при повторной проверке в 09:33:13 их было 0. Принудительного завершения сеансов не было.

| Параметр | До | Прогон | После |
|---|---|---|---|
| log_statement | none | mod | none |
| Настроек log_statement для ib_m5 в pg_db_role_setting | 0 | 1 | 0 |
| log_parameter_max_length | 0 | 0 | 0 |
| log_parameter_max_length_on_error | 0 | 0 | 0 |
| log_min_error_statement | error | error | error |

В 09:32:59.706 единственный ERROR прогона, PID 1068, при выполнении ОМ_бмккИнтеграцияТарифыРКО. В unit.log есть «Невосстановимая ошибка», строк [err] нет. В yax.log две строки [ERR]. Код клиента 0. Нет unitStatus.log, JUnit, result.rc, файлов Allure 0. Полный прогон не прошёл. Восстановить статусы всех 2 822 случаев по этому запуску нельзя.

### Контроль с отчётами для 24 модулей

В 09:33:18–09:35:38 выполнен отдельный прогон с filter.modules по всем 24 записям «Завершен модуль» из полного запуска M12. К первым десяти добавились

```text
ОМ_бмккIDMLDAP
ОМ_бмккODBC
ОМ_бмккProtego
ОМ_бмккReconPlatform1c_МетодыСервиса
ОМ_бмккReconPlatformAPI
ОМ_бмккReconPlatformProduce
ОМ_бмккSimpleKafkaConsumeСервер
ОМ_бмккSimpleKafkaProduceСервер
ОМ_бмккSimpleKafkaОбщегоНазначенияСервер
ОМ_бмккВыгрузкаПП
ОМ_бмккИнтеграцияTreasurySoxAudit
ОМ_бмккИнтеграцияКонтрагентовDaData
ОМ_бмккИнтеграцияМДМ
ОМ_бмккИнтеграцияПрограммныйИнтерфейс
```

В `m12-24/out` есть unitStatus.log = 1, unit.xml и 444 файла Allure. В 443 testcase и 443 результатах Allure совпало распределение — **430 passed, 11 failed, 2 skipped**. В JUnit нет error. Код клиента 0, строк [err] в каждом логе 0. Все 173 случая первой выборки присутствуют. Совпали падения, обе даты в каждом из них и пропущенные случаи. Все дополнительные 270 прошли, в том числе **29 из 29 в ОМ_бмккIDMLDAP**. В журнале БД за этот запуск нет ERROR и FATAL. После завершения log_statement = none, других клиентов 0.

### Следующий отказ

```text
0A000: gravity: refused (graph: lower: lowerv4: Shape: a spooled drain whose probe or a pipeline before the drain can show it ran (D2129) (node 6))
```

[Источник отказа D2129](../crates/gravity/lowerv4/src/ops/hashjoin/drain/spool_admit.rs#L24). Ниже форма STATEMENT с заменой литералов на условные параметры, одинаковые значения получили одинаковые номера. В журнале это обычные константы. Нужна отдельная минимизация на синтетических данных и сверка плана с 5455.

```sql
SELECT
	$1::bytea
	FROM _Reference63 T1
	LEFT OUTER JOIN _Reference63_VT718 T2
	ON ((T2._Reference63_IDRRef = T1._IDRRef)) AND (T2._Fld243 = CAST(0 AS NUMERIC))
	LEFT OUTER JOIN _Reference100 T3
	ON ($2::bytea = T1._Fld712_TYPE AND $3::bytea = T1._Fld712_RTRef AND T3._IDRRef = T1._Fld712_RRRef)
	LEFT OUTER JOIN _Reference100_VT1353 T4
	ON ($2::bytea = T1._Fld712_TYPE AND $3::bytea = T1._Fld712_RTRef AND T4._Reference100_IDRRef = T1._Fld712_RRRef)
	LEFT OUTER JOIN _Reference101 T5
	ON (($2::bytea = T1._Fld712_TYPE AND $4::bytea = T1._Fld712_RTRef AND T5._IDRRef = T1._Fld712_RRRef)) AND (T5._Fld243 = CAST(0 AS NUMERIC))
	LEFT OUTER JOIN _Reference101_VT1386 T6
	ON (($2::bytea = T1._Fld712_TYPE AND $4::bytea = T1._Fld712_RTRef AND T6._Reference101_IDRRef = T1._Fld712_RRRef)) AND (T6._Fld243 = CAST(0 AS NUMERIC))
	WHERE ((T1._Fld243 = CAST(0 AS NUMERIC))) AND ((T1._IDRRef = $5::bytea) AND COALESCE(T2._Fld720,TRUE) = TRUE AND (NOT ((((CASE WHEN T2._Fld721_TYPE IS NULL THEN CASE WHEN T4._Fld1355RRef IS NULL THEN T6._Fld1388_TYPE ELSE $2::bytea END ELSE T2._Fld721_TYPE END) IS NULL AND (CASE WHEN T2._Fld721_TYPE IS NULL THEN CASE WHEN T4._Fld1355RRef IS NULL THEN T6._Fld1388_RTRef ELSE CASE WHEN T4._Fld1355RRef IS NOT NULL THEN $6::bytea END END ELSE T2._Fld721_RTRef END) IS NULL AND (CASE WHEN T2._Fld721_TYPE IS NULL THEN CASE WHEN T4._Fld1355RRef IS NULL THEN T6._Fld1388_RRRef ELSE T4._Fld1355RRef END ELSE T2._Fld721_RRRef END) IS NULL)))) AND COALESCE(T3._Fld1334,T5._Fld1371) = TRUE) LIMIT 1;
```

## Изменённые файлы и план коммитов

1. Распознавание реализации и правило в effects — `crates/gravity/decompose/src/catalog/mod.rs`, `crates/gravity/hosts/src/facts.rs`, `crates/gravity/decompose/src/effects/read.rs`. Вместе с ними регрессия `crates/contrib/mchar/sql/mvarchar_material_join.sql` после добавления mchar из предыдущих этапов.
2. Методика, сверка, установка и результаты — `docs/1c-m12-report.md`.

Коммитов и push нет. Прежние изменения рабочего дерева не включены в этот перечень. Профили, журналы и отчёты YAxUnit оставлены во временном каталоге за пределами репозитория.
