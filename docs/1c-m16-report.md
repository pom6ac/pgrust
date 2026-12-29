# M16. Полный профиль YAxUnit после увеличения памяти Docker

29 декабря 2026 года. Время в UTC.

**Полный профиль завершён на второй сборке M16.** Из 2822 случаев выполнено 2812, ещё 10 явно пропущены. По [критериям CI](cicd-unit-tests.md) прогон не прошёл. Из 15 падений 12 связаны с часовым поясом, ещё 3 относятся к проверкам конфигурации. Оба отказа СУБД устранены. Нехватка памяти при входе не повторилась.

| Итоговый запуск | Учтено | Прошли | Упали | Пропущены | unitStatus | [err] unit.log / yax.log | Время |
|---|---:|---:|---:|---:|---:|---|---|
| aftercontrol, без отбора модулей | 2822 / 2822 | 2797 | 15 | 10 | 1 | 0 / 0 | 12 мин 31,750 с |

Артефакты в `/tmp/m16.sVNE2w/aftercontrol/out`. Клиент работал с 13:22:05.466 до 13:34:37.218, код процесса 0. Длительности измерены монотонными часами. В yax.log 2824 записи о завершении, 2822 разных номера без разрывов, два повтора с теми же названиями (812, 813). Завершены 171 уникальный модуль. Последнее завершение теста в 13:34:06.316. Числа взяты из одного прогона. JUnit и все 2822 результата Allure совпали по имени, контексту, статусу и числу повторений.

**СУБД.** В журнале pgrust-m5 за время итогового запуска 0 ERROR, FATAL, PANIC и отказов Gravity. В ОМ_бмккApprovalsAI прошли 148 из 148, в ОМ__ДемоApprovalsAI 24 из 24. В JUnit 0 error. Следующего отказа СУБД нет. SQL двух исправленных отказов приведён ниже. В 13:34:43 подтверждены log_statement = none, отсутствие соответствующих записей для ib_m5 и отсутствие других клиентских подключений. На протяжении M16 log_statement оставался none. Для сбора SQL хватило log_min_error_statement = error, SET и RESET не требовались.

### Все 15 падений итогового запуска

Все 15 записей JUnit имеют тип «Утверждений», контекст «Сервер». Номера строк ниже относятся к локальным исходникам bozon-mkk и сверены со стеком JUnit в местах падений.

| Класс | Модуль и проверка | Число | Ожидание и результат |
|---|---|---:|---|
| Среда, UTC+3 | ОМ_Facade1CФайловыеШары — СписокФайловSMB_v2, ПоискФайловSMB_v2, SHARE_21_СписокФайловSMB_v2_SizeПустаяСтрока, СписокФайловSFTP_v2, ПоискФайловSFTP_v2 | 5 | modificationDate в 03:26:16, получено 00:26:16 |
| Среда, UTC+3 | ОМ_бмккFacade1C — СписокФайлов (Истина и Ложь), ПоискФайлов (Истина и Ложь), F1C_11_СписокФайлов_SizeПустаяСтрока | 5 | modificationDate в 03:26:16, получено 00:26:16 |
| Среда, UTC+3 | ОМ_бмккFacade1CТранзит.ТранзитИдентификаторыБанковскихВыписок | 1 | createDateTime в 03:26:16, получено 00:26:16 |
| Среда, UTC+3 | ОМ_бмккИнтеграцияПрограммныйИнтерфейсHTTP.СЕР_02_СериализацияВJSON_ПустойЗапросИВариантЗаписиДаты | 1 | Ожидалось 2026-10-25T07:30:00Z, получено 2026-10-25T10:30:00Z |
| Assert конфигурации | ОМ_бмккСверочнаяПлатформа.ФормированиеСегментовСверок_Зарегистрирована_ФормируетСегменты | 1 | «Номер сегмента» на позиции 0 равен 3 вместо 0 |
| Assert конфигурации | ОМ_бмккЗапросыВСервисы.ОбработкаОчереди_ОшибкаГруппы_ОткатИОстановкаТекущегоЗапуска | 1 | Мокито зарегистрировал 0 вызовов ВыполнитьЗапрос вместо 1 |
| Assert конфигурации, зависимость от времени | ОМ_бмккФайлыЗагрузкиБанковскихВыписокKafkaS3.УдалитьЕслиСовпадает_СвежаяДатаНестаршеГраницы_Ложь | 1 | «Свежая запись не удаляется по сроку» вернула Истина вместо Ложь |

**Прежние 11 расхождений подтверждены.** Мультимножество имён и значений expected/actual из M13 полностью вошло в JUnit итогового запуска. Подробности и проверка сегментов приведены в [разборе контроля](#классификация-проверок-в-контроле). В двенадцатой проверке времени в строках 75–86 тест задаёт 10:30 и ожидает, что при сериализации в UTC из локального времени вычтутся три часа. На стенде смещения нет. Источник настройки часового пояса внутри 1С не менялся.

В проверке очереди (строки 1518–1561) сценарий с двумя группами и ошибкой Protego перехватывает исключение диспетчера и затем безусловно проверяет счётчик. В соседнем тесте зафиксирован пропуск из-за чужих записей очереди. Повлияли ли они на этот счётчик, по отчётам установить нельзя.

В KafkaS3 дата записи и граница берутся отдельными вызовами ТекущаяДатаСеанса() (строки 876–877 и 338). По Allure тест шёл с 13:33:01.983 до 13:33:02.048, пересёк границу секунды. В ManagerModule.bsl регистра на строке 449 запись сохраняется при ДатаЗаписи >= ГраницаСрока. Если время изменилось между двумя вызовами, запись уже старше границы. Это вероятная причина, сами значения часов не отражены в отчёте. В тесте стоит использовать один момент для обеих дат.

**10 пропусков.** Семь совпадают с категориями контроля 88 модулей. Ещё два в ОМ_бмккЗапросыВСервисы связаны с записями чужой очереди и отсутствием метода ПолучитьЛогиныПользователей. Последний в ОМ_бмккКафкаСоединениеПокрытие связан с недоступностью нативной компоненты клиента Kafka.

Дальше требуется согласовать часовой пояс в тестах сериализации и чтения дат, проверить сегменты без зависимости от порядка, изолировать тест очереди и устранить зависимость теста KafkaS3 от смены секунды. Конфигурация и тесты 1С не изменялись.

## Готовность стенда

Docker Desktop выделил VM 4 108 075 008 байт (3,826 ГиБ). В /proc/meminfo из pgrust-m5 перед запуском MemTotal 4 011 792 КиБ, MemAvailable 2 424 276 КиБ. По docker stats у 1c-server занято 956,5 МиБ, у pgrust-m5 251,6 МиБ. Образ pgrust-dev:m15 (36a1094fdc7a), SHA-256 postgres совпал с [M15](1c-m15-report.md). Резерв pgrust-m5-before-m15 остановлен с кодом 0. На host.docker.internal:5455 запрос SELECT 1 в oracle1c от probe вернул 1, версия PostgreSQL 18.6.

Проба TCP на 127.0.0.1 внутри pgrust-m5 до запуска отклонена по явному правилу reject. При штатной локальной проверке через сокет /tmp в ib_m5 получены SELECT 1, log_statement = none, log_min_error_statement = error, оба лимита log_parameter_max_length и log_parameter_max_length_on_error равны 0. Настроек log_statement для ib_m5 в pg_db_role_setting и других клиентских подключений нет.

## Запуск профиля

[Команда CI](cicd-unit-tests.md) в [варианте M12](1c-m12-report.md#как-проверялся-запуск) для pgrust_m5, клиент 8.3.27.2490 в foreground. В копии ../bozon-mkk/tools/unitSettings.json оставлены фильтры YAXUNIT и unit, заданы абсолютные пути и отдельный out/yax.log. Каталог материалов `/tmp/m16.sVNE2w`.

### Ошибка подключения до YAxUnit

В full с 12:35:31.099 до 12:36:15.586 (44,487 с) код процесса и result.rc равны 1. В unit.log 0 строк [err], файл содержит сообщение «Соединение с сервером баз данных разорвано администратором» и причину отказа. За время запуска в журнале pgrust-m5 738 сообщений с SQLSTATE 28000 одного вида.

```text
FATAL: no pg_hba.conf entry for host "172.22.0.4", user "postgres", database "ib_m5", no encryption
```

Сеть 1c-pgrust_default показывает pgrust-m5 на 172.22.0.2, 1c-server на 172.22.0.4 и 1c-pgrust-db на 172.22.0.3. По pg_hba_file_rules единственное разрешающее правило TCP для postgres относится к 172.22.0.3/32, прежнему адресу 1c-server в [M5](1c-m5-report.md). Правило теперь соответствует другому контейнеру.

Это отказ доступа на этапе подключения. Тестовый SQL не поступил, сообщения о нехватке памяти нет. Подтверждено 0 завершений из 2822. Файлов yax.log, unitStatus.log и unit.xml нет, Allure пуст. Прошедшие, упавшие и пропущенные неизвестны. Проверить 11 расхождений UTC+3 по этой попытке нельзя. В 12:36:32 повторно подтверждены log_statement = none, 0 записей настройки и 0 других клиентов.

### Восстановление доступа

По согласованию с координатором в pgrust-m5 сохранена копия `/data/pgdata/pg_hba.conf.20261229T123822Z.bak`. Перед заменой проверено побайтное совпадение копии с исходным файлом.

| Файл /data/pgdata/pg_hba.conf | Правило |
|---|---|
| До, строка 127 | `host all postgres 172.22.0.3/32 trust` |
| После, строка 119 | `host all postgres 172.22.0.0/16 trust` |

Подсеть /16 совпадает с локальной мостовой сетью Docker `1c-pgrust_default`. Адрес 1c-server внутри сети может меняться при перезапуске Docker. Теперь подключиться под postgres без пароля ко всем БД может любой контейнер этой подсети. У pgrust-m5 единственная сеть, порт 5432 на хосте не опубликован. Это правило предназначено только для локального стенда.

В 12:38:28.492 pg_reload_conf() вернул true. До и после перечитывания pg_hba_file_rules показал семь правил без ошибок. Новое правило первое среди TCP, перед reject. Других TCP trust нет. Правила локального сокета и loopback не изменены.

В 1c-server нет psql в PATH, /usr, /opt и /bin. Для проверки запущен одноразовый клиент в сетевом пространстве 1c-server, без установки пакетов или изменения контейнера. В 12:38:28.836 получены `172.22.0.4|172.22.0.2|ib_m5|1` и `none`.

```sh
docker run --rm --read-only --cap-drop=ALL --network container:1c-server \
  --entrypoint /usr/bin/psql pgrust-dev:m15 -wXAt -h pgrust-m5 -U postgres -d ib_m5 \
  -v ON_ERROR_STOP=1 -c 'select inet_client_addr(),inet_server_addr(),current_database(),1; show log_statement;'
```

### Полный профиль на M15

В profile с 12:38:32.577 до 12:45:12.242 (399,663 с по монотонным часам) подтверждено **1742 из 2822**. Все 1744 пары «номер, название» в журнале завершений совпали с [M14](1c-m14-report.md). Номера 812 и 813 повторяются. Завершились 88 уникальных модулей. Код клиента 0, в unit.log «Невосстановимая ошибка», строк [err] в unit.log и yax.log соответственно 0 и 2. Нет unitStatus.log, result.rc, JUnit или результатов Allure. Распределение по статусам неизвестно.

В 12:45:11.861 в ОМ_бмккApprovalsAI появился единственный ERROR прогона, PID 1837, SQLSTATE 0A000. Сообщение Gravity на этот раз относится к Incremental Sort под Unique.

```text
gravity: refused (graph: lower: lowerv4: Shape: an incremental sort under a Unique a LIMIT stops whose rows can raise past PostgreSQL's batches, its stop not exact (D449's rule) (node 13))
```

### Минимальный SQL и эталон

На изолированном M15 следующий запрос дал тот же отказ на узле 3. На 5455 получена строка `\x616263646566676831|1`. В обоих планах Limit → Unique → Incremental Sort по k, n с Presorted Key k → Index Scan. В фильтре у M15 mvarchar_icase_cmp, у эталона оператор <>.

```sql
BEGIN;
SET LOCAL enable_seqscan = off;
SET LOCAL enable_hashagg = off;
SET LOCAL enable_sort = off;
CREATE TEMP TABLE m(k bytea, n numeric(10,0), v mvarchar(20));
CREATE INDEX ON m(k);
INSERT INTO m VALUES ('abcdefgh1',2,'A'),('abcdefgh1',1,'A'),('abcdefgh2',0,'B');
ANALYZE m;
SELECT DISTINCT k,n FROM m WHERE v <> ''::mvarchar ORDER BY 1 LIMIT 1;
ROLLBACK;
```

В [регрессии](../crates/contrib/mchar/sql/bytea_distinct_limit.sql) первая проба добавляет INSERT во временную таблицу и константу numeric, как в запросе 1С. M15 отказывает на узле 5. Вторая проба различает ключи с одинаковыми первыми восемью байтами. В PostgreSQL первая порция под Unique читает 32 строки и первую строку следующей группы. На 5455 выражение 99/(34-n) даёт 3 в первой строке без ошибки, а замена на 99/(33-n) даёт division by zero. На M15 исходный вариант получает D449 на узле 3.

### Контроль 88 модулей на M15

Каталог control, 12:45:29.111–12:51:59.023, 389,910 с. В filter.modules переданы все 88 разных имён из строк «Завершен модуль» в profile. Код клиента 0, unitStatus = 1, [err] 0 / 0. JUnit и Allure совпали по именам, контексту, статусу и числу повторений. Из 1742 случаев прошли 1723, упали 12, пропущены 7. В PostgreSQL нет ERROR, FATAL, PANIC. Это отдельная выборка. Её результаты нельзя переносить в прерванный профиль.

### Классификация проверок в контроле

**Среда.** Во всех 11 случаях совпали имена, число повторений и поля JUnit expected/actual с M13. Ожидалось `2026-02-01T03:26:16`, получено `2026-02-01T00:26:16`. В [разборе M12](1c-m12-report.md#первый-завершённый-прогон-и-11-падений) показан путь от JSON имитации HTTP-ответа с меткой `2026-02-01T00:26:15.967Z` до сравнения в 1С. В первых десяти случаях поле modificationDate, в последнем createDateTime. Тесты ожидают UTC+3, результат соответствует UTC. Параметры Истина и Ложь указаны по регистрации. Часовые пояса не менялись.

| Модуль | Проверки | Случаев |
|---|---|---:|
| ОМ_Facade1CФайловыеШары | СписокФайловSMB_v2, ПоискФайловSMB_v2, SHARE_21_СписокФайловSMB_v2_SizeПустаяСтрока, СписокФайловSFTP_v2, ПоискФайловSFTP_v2 | 5 |
| ОМ_бмккFacade1C | СписокФайлов (Истина и Ложь), ПоискФайлов (Истина и Ложь), F1C_11_СписокФайлов_SizeПустаяСтрока | 5 |
| ОМ_бмккFacade1CТранзит | ТранзитИдентификаторыБанковскихВыписок | 1 |

**Assert конфигурации.** `ОМ_бмккСверочнаяПлатформа.ФормированиеСегментовСверок_Зарегистрирована_ФормируетСегменты`, проверка «Номер сегмента». На позиции 0 получено 3. По стеку JUnit и локальным исходникам bozon.YAXUNIT в Module.bsl этого модуля на строке 311 проверяется второй сценарий с размером порции 100. Проверка длины пройдена. На строках 1339–1345 тест сравнивает ИдентификаторСегмента с индексом строки. ЗаписиРегистраСверки на строках 1205–1211 отбирает записи по идентификатору сверки через ЮТЗапросы.Записи. В ЮТЗапросы:124–128,288 и ЮТЗапросыСлужебныйКлиентСервер:21–35 порядок не задан. ЮТЗапросыСлужебныйСервер:246–249 добавляет УПОРЯДОЧИТЬ ПО только для непустого порядка. Позиция строки без сортировки не гарантирована. Проверить состав сегментов независимо от порядка можно сравнением по ключу или сортировкой перед проверкой. Полный состав по одной ошибке неизвестен.

**Пропуски.** По JUnit один тест требует монопольного доступа, один помечен UMFO-13406, пять помечены UMFO-13089. Признаков отказа СУБД в контроле нет.

## Исправление и проверка M16

При DISTINCT с LIMIT PostgreSQL передаёт первой порции Incremental Sort под Unique только часть входа. Прочитав лишние строки, можно получить ошибку вычисления за этой границей. Для последовательного чтения Gravity уже воспроизводит объём порций в [Batches](../crates/gravity/lowerv4/src/ops/sort/inc_batches.rs). Для ключа bytea, у которого слово сортировки содержит только первые байты, нельзя определить границу групп по этому слову. Поэтому M15 не включал остановку, а D449 запрещал прочитать весь вход с потенциально ошибочным вычислением.

Теперь для одного предварительно отсортированного ключа в форме с Unique используется та же [проверка равенства](../crates/gravity/lowerv4/src/ops/sort/topk_rows.rs), что и у ограниченной сортировки. Условия tested_by_image требуют сравнения по байтам без пользовательского компаратора. [IncEnd](../crates/gravity/lowerv4/src/ops/sort/incremental.rs) сохраняет два слова образа предыдущего ключа. При совпадении слов сортировки проверяется ещё и равенство образов. Результат используется как внутри серии, так и при её выгрузке. Порядок сортировки и проверка D449 сохранены.

- Сборка arm64 в foreground 12:52:04–12:53:03 по [Dockerfile](../scripts/1c-m4/Dockerfile). Cargo 46,60 с. Для pgrust-dev:m16 поверх m16-base добавлена локаль ru_RU.utf8 с возвратом к USER nobody.
- В изоляции без сети и рабочих томов все 113 строк 13 файлов mchar/sql и fulleq/sql совпали с 5455 по diff через psql -wXqAt -v ON_ERROR_STOP=1. В новых проверках получены `\x616263646566676831|1|1` и `\x61626364656667683031|3`. Перенос деления на ноль в строку 33 дал ошибку на обеих системах. На 35 000 входных строк с NULL, повторяющимися префиксами, work_mem = 64kB, разными направлениями сортировки, OFFSET и DISTINCT ON совпали ещё 348 строк.
- `git diff --check` прошёл. В `python3 -B crates/gravity/lint/rules/run.py --root "$PWD" --base HEAD` код 1. Все 22 строки FAIL совпали с M15. Rust-тесты и проверка всего workspace не запускались.

### Первая установка

В pg_stat_activity по всему кластеру других клиентов 0. Fast shutdown в 12:53:49.659. FATAL 57P01 при остановке относится к фоновому процессу pgrcolumnar front launcher (PID 1031). Контрольная точка завершена в 12:53:50.017, штатная остановка в 12:53:50.045, код 0.

```sh
docker stop --signal SIGINT --timeout -1 pgrust-m5
# Проверить журнал и exited 0.
docker rename pgrust-m5 pgrust-m5-before-m16
docker run -d --name pgrust-m5 --network 1c-pgrust_default --ulimit stack=67108864:67108864 -v pgrust-m5-data:/data --restart unless-stopped pgrust-dev:m16
```

M16 готов с 12:54:01.614. SHA-256 postgres `c6375fea030d391ac598d81d8fbd7aa7a2024b4d600b806733a98d02832b2ae2` совпал с проверенным в изоляции. В ib_m5 и ib_m5_en SELECT 1 и SHOW log_statement дали 1 и none. Правила после замены контейнера сохранились. Обе новые SQL-проверки прошли в ib_m5. Полный пример приведён в приложении.

| Контейнер | Образ | Состояние после установки |
|---|---|---|
| 14baa1a90f6b, pgrust-m5-before-m16 | pgrust-dev:m15, 36a1094fdc7a | остановлен |
| 9a435aaaff8a, pgrust-m5-m16-v1-stopped | первая сборка M16, 0206bfa36ce2 | остановлен перед второй установкой |
| 986f5e6b693b, pgrust-m5 | pgrust-dev:m16, 020bc9d42035 | работает |

### Первый прогон на M16 и второй отказ

Каталог m16, 12:54:07.451–13:02:30.924, 503,472 с. Завершилось **1890 из 2822** в 89 модулях. В журнале 1892 завершения, снова повторились 812 и 813. В 13:02:26.243 завершился ОМ_бмккApprovalsAI, добавив 148 подтверждённых тестов. Код клиента 0, «Невосстановимая ошибка», [err] 0 / 2. Нет unitStatus.log, result.rc, JUnit или результатов Allure. Распределение по статусам неизвестно.

В 13:02:30.498 при запуске ОМ__ДемоApprovalsAI единственный ERROR прогона, PID 1061, SQLSTATE 42725, `operator is not unique: mchar = mvarchar`. У _Code тип mchar(9). Воспроизведение и SQL из STATEMENT с заменой литерала на demo приведены ниже.

```sql
SELECT 'a'::mchar = 'A'::mvarchar;
SELECT T1._IDRRef FROM _Reference85 T1
WHERE (T1._Code = 'demo'::mvarchar) AND (T1._Marked = FALSE) AND (T1._Folder) = TRUE AND (T1._Fld1089 = FALSE)
ORDER BY (T1._IDRRef) LIMIT 2;
```

На первой сборке воспроизведены и ошибка минимального SELECT, и отказ на EXPLAIN второго запроса. На 5455 первый SELECT даёт true. Там есть точный оператор для обоих направлений. У pgrust были только однотипные операторы и два неявных приведения. У обеих перегрузок по одному совпадающему аргументу. До правки amvalidate для обоих классов icase_ops возвращал false с сообщением о недостающих перекрёстных операторах.

В [расширение mchar](../crates/contrib/mchar/extension/mchar--2.2.2.sql#L152) добавлены оба направления сравнения. Использована существующая реализация сравнения UTF-16LE. Чтобы индекс по _Code участвовал в поиске, дополнено семейство icase_ops. [Валидатор B-tree](../crates/backend/access/nbtree/nbt_validate/src/lib.rs#L175) требует все пять стратегий и компаратор для каждой пары. Перекрёстные операторы за пределами этих стратегий не добавлялись.

### Вторая установка

Повторная сборка той же командой с 13:04:11 до 13:04:30, Cargo 8,56 с. Хеш postgres не изменился. В изоляции проверены создание расширения с нуля, обновление уже установленного расширения, откат DDL и повторное применение. Оба amvalidate после обновления дают true. На синтетических данных [регрессии](../crates/contrib/mchar/sql/mchar_mixed.sql) EXPLAIN (COSTS OFF) с enable_seqscan=off совпал с 5455, Index Scan с Index Cond по _Code. Первыми получены `\x61` и `\x62`. Включая эту проверку, в изоляции совпали 120 строк 14 файлов с 5455. После добавления матрицы десяти сравнений файл mchar_mixed.sql повторён в ib_m5 и на 5455. Совпали все 11 его строк, включая 4 новых, всего 124 строки по файлам.

Перед повторной остановкой клиентов 0. Fast shutdown в 13:04:59.286, FATAL 57P01 для фонового pgrcolumnar front launcher, PID 1031. Завершение контрольной точки в 13:04:59.509, штатная остановка в 13:04:59.540 с кодом 0. Использованы те же команды установки с переименованием первой сборки в pgrust-m5-m16-v1-stopped. Резерв M15 сохранён. Готовность в 13:05:11.440. Обе базы вернули 1 и none. В 13:05:12 при нуле других клиентов обновлён каталог расширения только в ib_m5. В отдельном соединении проверены 12 функций и 10 операторов в составе mchar, оба amvalidate и поиск по _reference85_4 с синтетическим кодом (0 строк). DDL в ib_m5_en не менялся.

### Прерванные запуски второй сборки

Каталог m16b, 13:05:17.673–13:11:27.030 (369,355 с). 1050 уникальных завершений из 2822, 52 модуля. Повторы номеров 812 и 813. Последняя запись в 13:11:10.024 соответствует запуску ОМ_бмккСогласованиеИзменений. Клиент завершился по SIGTERM (−15). Источник сигнала не установлен. В unit.log и yax.log [err] 0 / 0. В PostgreSQL за интервал нет ERROR, FATAL или PANIC. Нет сообщения о нехватке памяти, unitStatus, JUnit или результатов Allure. Числа прошедших, упавших и пропущенных неизвестны. В 13:15:13 в кластере других клиентов 0, log_statement = none.

В repeat в 13:15:22.018–13:18:09.338 (167,319 с) подтверждено 813 завершений из 2822, 37 модулей. Клиент вернул 0. На старте ОМ_бмккПеременныеОкруженияКлиентСервер в 13:18:03.566 в yax.log «Невосстановимая ошибка» и «Ошибка формата потока». В unit.log и yax.log [err] 0 / 2. Нет unitStatus, JUnit или результатов Allure, распределение статусов неизвестно. В PostgreSQL нет ERROR, FATAL или PANIC. Контейнер pgrust-m5 не перезапускался. Источник ошибки потока не установлен.

В retry с 13:18:23.886 до 13:20:56.155 (152,268 с) снова 813 завершений и 37 модулей. Та же «Ошибка формата потока» в 13:20:50.222, код клиента 0, [err] 0 / 2. Итоговых файлов нет, ошибок PostgreSQL нет.

В two с 13:21:11.047 до 13:21:59.825 (48,777 с) с filter.modules только для ОМ_бмккПеременныеОкруженияКлиентСервер и ОМ__ДемоApprovalsAI прошёл **31 тест из 31** (7 и 24 соответственно). Код клиента и unitStatus равны 0, [err] 0 / 0. JUnit и Allure совпали. Ошибок СУБД нет. Отдельно ошибка потока не воспроизвелась.

### Откат

Для полного отката дождаться отсутствия клиентов. Сначала отменить изменения каталога в ib_m5 по инструкции в приложении. При ошибке остановить откат. Затем остановить M16 тем же SIGINT, подтвердить штатное завершение, переименовать его в pgrust-m5-m16-stopped, вернуть резерву имя pgrust-m5, запустить и проверить обе базы и хеш M15. Том pgrust-m5-data общий, запускать одновременно нельзя. Откат контейнера не восстанавливает данные тома или pg_hba.conf. Резервный файл содержит старый адрес 1c-server, перед восстановлением проверить текущие адреса.

## Изменения и план коммитов

1. Остановка Incremental Sort и регрессия — `crates/gravity/lowerv4/src/frame/px.rs`, `crates/gravity/lowerv4/src/ops/sort/incremental.rs`, `crates/gravity/lowerv4/src/ops/sort/topk_rows.rs`, `crates/contrib/mchar/sql/bytea_distinct_limit.sql`. Регрессию добавлять после включения mchar из предыдущих этапов.
2. Перекрёстное сравнение и индексная проверка — `crates/contrib/mchar/extension/mchar--2.2.2.sql` и `crates/contrib/mchar/sql/mchar_mixed.sql`.
3. Отчёт — `docs/1c-m16-report.md`.

Правило доступа и резервная копия находятся на томе стенда. Коммитов и push нет.

## Приложение. INSERT из ОМ_бмккApprovalsAI

В STATEMENT заменены литералы bytea с сохранением повторов. Исходные таблицы заменены временными с нужными полями, в первой одна синтетическая строка, во второй девять. Типы приёмника выбраны для воспроизведения. В сеансе 1С параметры планировщика не менялись. В репродукторе для получения Incremental Sort на узле 13 нужен SET LOCAL enable_sort=off. Без него M15 выбрал другой план и выполнил обезличенный запрос. С ним M15 воспроизвёл отказ на временных и штатных источниках, а M16 и PostgreSQL 18.6 на временных вернули `\x69643030303030303030303030303031|2|1`. При чтении штатных таблиц с синтетическими ключами на M16 0 строк, ошибок нет, EXPLAIN (COSTS OFF) совпал с M15.

```sql
BEGIN;
SET LOCAL enable_sort=off;
CREATE TEMP TABLE _Reference6216 (_fld243 numeric(7,0), _idrref bytea, _fld6239 mvarchar(20), _fld6240 numeric(10,0), _fld6241rref bytea, _fld6242rref bytea, _fld6243rref bytea, _fld6249rref bytea, _marked boolean, _fld6244 boolean);
CREATE UNIQUE INDEX _reference6216_s_hpk ON _reference6216 (_fld243,_idrref);
CREATE TEMP TABLE _Reference6216_vt6266 (_fld243 numeric(7,0), _reference6216_idrref bytea, _keyfield bytea, _fld6271rref bytea, _fld6272 numeric(10,0), _fld6275rref bytea, _fld6278 mvarchar(100), _fld6279 numeric(10,0), _fld6283 mvarchar(100), _fld6285 mvarchar(100), _fld6292 boolean);
CREATE UNIQUE INDEX _reference6216_vt6266_sk ON _reference6216_vt6266 (_fld243,_reference6216_idrref,_keyfield);
INSERT INTO _Reference6216 VALUES (0,'id00000000000001','A',2,'id00000000000006','id00000000000010','id00000000000003','id00000000000011',false,false);
INSERT INTO _Reference6216_vt6266 SELECT 0,'id00000000000001',i::text::bytea,'id00000000000010',2,'id00000000000008','',0,'','',false FROM generate_series(1,9) i;
ANALYZE _Reference6216;
ANALYZE _Reference6216_vt6266;
CREATE TEMP TABLE tt190 (_Q_000_F_000RRef bytea, _Q_000_F_001 numeric(10,0), _Q_000_F_002 numeric(1,0));
INSERT INTO pg_temp.tt190 (_Q_000_F_000RRef, _Q_000_F_001, _Q_000_F_002) SELECT DISTINCT
  T1._IDRRef,
  T1._Fld6240,
  CAST(1 AS NUMERIC)
  FROM _Reference6216 T1
  INNER JOIN _Reference6216_VT6266 T2
  ON (T1._IDRRef = T2._Reference6216_IDRRef)
  WHERE (((T1._Fld243 = CAST(0 AS NUMERIC)))
  AND (T2._Fld243 = CAST(0 AS NUMERIC)))
  AND ((T1._IDRRef IN ('id00000000000001'::bytea, 'id00000000000002'::bytea))
  AND (T1._Fld6243RRef IN ('id00000000000003'::bytea, 'id00000000000004'::bytea))
  AND (T1._Marked = FALSE)
  AND (T1._Fld6244 = FALSE)
  AND (T1._IDRRef <> 'id00000000000005'::bytea)
  AND (T1._Fld6239 <> ''::mvarchar)
  AND (T1._Fld6240 > CAST(0 AS NUMERIC))
  AND (T1._Fld6241RRef IN ('id00000000000006'::bytea, 'id00000000000007'::bytea))
  AND (T2._Fld6272 = T1._Fld6240)
  AND (T2._Fld6275RRef IN ('id00000000000008'::bytea, 'id00000000000009'::bytea))
  AND (T2._Fld6292 = FALSE)
  AND (T2._Fld6279 = CAST(0 AS NUMERIC))
  AND (T2._Fld6278 = ''::mvarchar)
  AND (T2._Fld6283 = ''::mvarchar)
  AND (T2._Fld6285 = ''::mvarchar)
  AND (T1._Fld6241RRef = 'id00000000000006'::bytea)
  AND (T1._Fld6242RRef = 'id00000000000010'::bytea)
  AND (T2._Fld6271RRef = 'id00000000000010'::bytea)
  AND (T1._Fld6249RRef = 'id00000000000011'::bytea)
  AND (NOT ((EXISTS(SELECT
  1
  FROM _Reference6216_VT6266 T3
  WHERE (((T3._Fld243 = CAST(0 AS NUMERIC)))
  AND ((T3._Fld6271RRef = 'id00000000000012'::bytea)))
  AND ((T1._IDRRef = T3._Reference6216_IDRRef)
  AND (T1._Fld6240 = T3._Fld6272))))))
  AND (NOT ((EXISTS(SELECT
  1
  FROM _Reference6216_VT6266 T4
  WHERE (((T4._Fld243 = CAST(0 AS NUMERIC)))
  AND (T4._Fld6292 = TRUE
  AND (T4._Fld6271RRef = 'id00000000000013'::bytea)))
  AND ((T1._IDRRef = T4._Reference6216_IDRRef)
  AND (T1._Fld6240 = T4._Fld6272))))))
  AND (NOT ((EXISTS(SELECT
  1
  FROM _Reference6216_VT6266 T5
  WHERE (((T5._Fld243 = CAST(0 AS NUMERIC)))
  AND ((T5._Fld6275RRef IN ('id00000000000014'::bytea, 'id00000000000015'::bytea))))
  AND ((T1._IDRRef = T5._Reference6216_IDRRef)
  AND (T1._Fld6240 = T5._Fld6272))))))
  AND (NOT ((EXISTS(SELECT
  1
  FROM _Reference6216_VT6266 T6
  WHERE (((T6._Fld243 = CAST(0 AS NUMERIC)))
  AND ((T6._Fld6283 <> ''::mvarchar)))
  AND ((T1._IDRRef = T6._Reference6216_IDRRef)
  AND (T1._Fld6240 = T6._Fld6272))))))
  AND (NOT ((EXISTS(SELECT
  1
  FROM _Reference6216_VT6266 T7
  WHERE (((T7._Fld243 = CAST(0 AS NUMERIC)))
  AND ((T7._Fld6285 <> ''::mvarchar)))
  AND ((T1._IDRRef = T7._Reference6216_IDRRef)
  AND (T1._Fld6240 = T7._Fld6272))))))
  AND (NOT ((EXISTS(SELECT
  1
  FROM _Reference6216_VT6266 T8
  WHERE (((T8._Fld243 = CAST(0 AS NUMERIC)))
  AND ((T8._Fld6271RRef = 'id00000000000013'::bytea)
  AND (T8._Fld6279 > CAST(0 AS NUMERIC))))
  AND ((T1._IDRRef = T8._Reference6216_IDRRef)
  AND (T1._Fld6240 = T8._Fld6272))))))
  AND (NOT ((EXISTS(SELECT
  1
  FROM _Reference6216_VT6266 T9
  WHERE (((T9._Fld243 = CAST(0 AS NUMERIC)))
  AND ((T9._Fld6271RRef = 'id00000000000013'::bytea)
  AND (T9._Fld6278 <> ''::mvarchar)))
  AND ((T1._IDRRef = T9._Reference6216_IDRRef)
  AND (T1._Fld6240 = T9._Fld6272)))))))
  ORDER BY 1 LIMIT 1;
SELECT * FROM tt190; ROLLBACK;
```

## Приложение. Каталог mchar 2.2.2 в ib_m5

Для уже установленной версии 2.2.2 перед обновлением проверить отсутствие добавляемых перегрузок. Вместо комментария в транзакции ниже вставить [блок смешанных сравнений](../crates/contrib/mchar/extension/mchar--2.2.2.sql#L152) от комментария Both implicit casts до конца ALTER OPERATOR FAMILY. Заменить в этом блоке `MODULE_PATHNAME` на `$libdir/mchar`. Применялся psql -wXqAt -v ON_ERROR_STOP=1. При новой установке через CREATE EXTENSION этот шаг не нужен.

```sql
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL search_path=public, pg_catalog;
-- Здесь вставить блок из файла расширения по инструкции выше.
ALTER EXTENSION mchar ADD FUNCTION mc_mv_icase_cmp(mchar, mvarchar);
ALTER EXTENSION mchar ADD FUNCTION mc_mv_icase_lt(mchar, mvarchar);
ALTER EXTENSION mchar ADD OPERATOR < (mchar, mvarchar);
ALTER EXTENSION mchar ADD FUNCTION mc_mv_icase_le(mchar, mvarchar);
ALTER EXTENSION mchar ADD OPERATOR <= (mchar, mvarchar);
ALTER EXTENSION mchar ADD FUNCTION mc_mv_icase_eq(mchar, mvarchar);
ALTER EXTENSION mchar ADD OPERATOR = (mchar, mvarchar);
ALTER EXTENSION mchar ADD FUNCTION mc_mv_icase_ge(mchar, mvarchar);
ALTER EXTENSION mchar ADD OPERATOR >= (mchar, mvarchar);
ALTER EXTENSION mchar ADD FUNCTION mc_mv_icase_gt(mchar, mvarchar);
ALTER EXTENSION mchar ADD OPERATOR > (mchar, mvarchar);
ALTER EXTENSION mchar ADD FUNCTION mv_mc_icase_cmp(mvarchar, mchar);
ALTER EXTENSION mchar ADD FUNCTION mv_mc_icase_lt(mvarchar, mchar);
ALTER EXTENSION mchar ADD OPERATOR < (mvarchar, mchar);
ALTER EXTENSION mchar ADD FUNCTION mv_mc_icase_le(mvarchar, mchar);
ALTER EXTENSION mchar ADD OPERATOR <= (mvarchar, mchar);
ALTER EXTENSION mchar ADD FUNCTION mv_mc_icase_eq(mvarchar, mchar);
ALTER EXTENSION mchar ADD OPERATOR = (mvarchar, mchar);
ALTER EXTENSION mchar ADD FUNCTION mv_mc_icase_ge(mvarchar, mchar);
ALTER EXTENSION mchar ADD OPERATOR >= (mvarchar, mchar);
ALTER EXTENSION mchar ADD FUNCTION mv_mc_icase_gt(mvarchar, mchar);
ALTER EXTENSION mchar ADD OPERATOR > (mvarchar, mchar);
select opcname, amvalidate(oid) from pg_opclass where opcname in ('mchar_icase_ops','mvarchar_icase_ops') order by 1; select 'a'::mchar(9)='A'::mvarchar, 'B'::mvarchar='b'::mchar;
COMMIT;
```

Для отмены только этого обновления использована следующая транзакция в изоляции. В рабочей базе откат не выполнялся.

```sql
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL search_path=public, pg_catalog;
ALTER OPERATOR FAMILY icase_ops USING btree DROP
  FUNCTION 1 (mchar, mvarchar),
  OPERATOR 1 (mchar, mvarchar),
  OPERATOR 2 (mchar, mvarchar),
  OPERATOR 3 (mchar, mvarchar),
  OPERATOR 4 (mchar, mvarchar),
  OPERATOR 5 (mchar, mvarchar),
  FUNCTION 1 (mvarchar, mchar),
  OPERATOR 1 (mvarchar, mchar),
  OPERATOR 2 (mvarchar, mchar),
  OPERATOR 3 (mvarchar, mchar),
  OPERATOR 4 (mvarchar, mchar),
  OPERATOR 5 (mvarchar, mchar);
ALTER EXTENSION mchar DROP OPERATOR > (mvarchar, mchar);
DROP OPERATOR > (mvarchar, mchar);
ALTER EXTENSION mchar DROP FUNCTION mv_mc_icase_gt(mvarchar, mchar);
DROP FUNCTION mv_mc_icase_gt(mvarchar, mchar);
ALTER EXTENSION mchar DROP OPERATOR >= (mvarchar, mchar);
DROP OPERATOR >= (mvarchar, mchar);
ALTER EXTENSION mchar DROP FUNCTION mv_mc_icase_ge(mvarchar, mchar);
DROP FUNCTION mv_mc_icase_ge(mvarchar, mchar);
ALTER EXTENSION mchar DROP OPERATOR = (mvarchar, mchar);
DROP OPERATOR = (mvarchar, mchar);
ALTER EXTENSION mchar DROP FUNCTION mv_mc_icase_eq(mvarchar, mchar);
DROP FUNCTION mv_mc_icase_eq(mvarchar, mchar);
ALTER EXTENSION mchar DROP OPERATOR <= (mvarchar, mchar);
DROP OPERATOR <= (mvarchar, mchar);
ALTER EXTENSION mchar DROP FUNCTION mv_mc_icase_le(mvarchar, mchar);
DROP FUNCTION mv_mc_icase_le(mvarchar, mchar);
ALTER EXTENSION mchar DROP OPERATOR < (mvarchar, mchar);
DROP OPERATOR < (mvarchar, mchar);
ALTER EXTENSION mchar DROP FUNCTION mv_mc_icase_lt(mvarchar, mchar);
DROP FUNCTION mv_mc_icase_lt(mvarchar, mchar);
ALTER EXTENSION mchar DROP FUNCTION mv_mc_icase_cmp(mvarchar, mchar);
DROP FUNCTION mv_mc_icase_cmp(mvarchar, mchar);
ALTER EXTENSION mchar DROP OPERATOR > (mchar, mvarchar);
DROP OPERATOR > (mchar, mvarchar);
ALTER EXTENSION mchar DROP FUNCTION mc_mv_icase_gt(mchar, mvarchar);
DROP FUNCTION mc_mv_icase_gt(mchar, mvarchar);
ALTER EXTENSION mchar DROP OPERATOR >= (mchar, mvarchar);
DROP OPERATOR >= (mchar, mvarchar);
ALTER EXTENSION mchar DROP FUNCTION mc_mv_icase_ge(mchar, mvarchar);
DROP FUNCTION mc_mv_icase_ge(mchar, mvarchar);
ALTER EXTENSION mchar DROP OPERATOR = (mchar, mvarchar);
DROP OPERATOR = (mchar, mvarchar);
ALTER EXTENSION mchar DROP FUNCTION mc_mv_icase_eq(mchar, mvarchar);
DROP FUNCTION mc_mv_icase_eq(mchar, mvarchar);
ALTER EXTENSION mchar DROP OPERATOR <= (mchar, mvarchar);
DROP OPERATOR <= (mchar, mvarchar);
ALTER EXTENSION mchar DROP FUNCTION mc_mv_icase_le(mchar, mvarchar);
DROP FUNCTION mc_mv_icase_le(mchar, mvarchar);
ALTER EXTENSION mchar DROP OPERATOR < (mchar, mvarchar);
DROP OPERATOR < (mchar, mvarchar);
ALTER EXTENSION mchar DROP FUNCTION mc_mv_icase_lt(mchar, mvarchar);
DROP FUNCTION mc_mv_icase_lt(mchar, mvarchar);
ALTER EXTENSION mchar DROP FUNCTION mc_mv_icase_cmp(mchar, mvarchar);
DROP FUNCTION mc_mv_icase_cmp(mchar, mvarchar);
COMMIT;
```
