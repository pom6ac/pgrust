# M8. Присваивание между mchar и mvarchar при входе в 1С

29 декабря 2026 года. Время в UTC.

**Клиент 1С на pgrust_m5 выполнил исходный UPDATE и последующие записи без 42804 и 42883.** Исправлены установочный SQL и каталог тестовой БД ib_m5.

**Причина 42804 — неполный DDL расширения mchar.** В 07:44:18.953 журнал pgrust-m5 зафиксировал отказ UPDATE по полю `_Const2018._Fld2019`. В `ib_m5` тип поля `mchar(36)`, справа литерал с `::mvarchar`. Установленная 2.2.2 содержала лишь два приведения типов к самим себе. Тот же набор был в SQL репозитория и в образе pgrust-dev:m5.

## Сверка и исправление

В [эталоне](1c-reference-oracle.md) проверены `\dC m*char` и `pg_cast` (в том числе через 127.0.0.1:5455). В `.vendor/1c-pg-18.6/sources/0001-1C_FULL.patch` строки 7303–7317 содержат оба объявления `AS IMPLICIT`. Все четыре строки эталона и исправленного форка имеют `castcontext = i`, `castmethod = f`.

| Источник → цель | Функция | До M8 |
|---|---|---|
| mchar → mchar | mchar(mchar,integer,boolean) | Есть |
| mvarchar → mvarchar | mvarchar(mvarchar,integer,boolean) | Есть |
| mvarchar → mchar | mvarchar_mchar(mvarchar,integer,boolean) | Нет |
| mchar → mvarchar | mchar_mvarchar(mchar,integer,boolean) | Нет |

В [SQL расширения](../crates/contrib/mchar/extension/mchar--2.2.2.sql) добавлены оба перекрёстных приведения. В pgrust оба типа хранят UTF-16LE вместе с дополнением фиксированной строки. Для перехода к mchar достаточно встроенной функции mchar. В обратную сторону SQL-функция вызывает mchar_mvarchar_impl, привязанную к встроенной mvarchar, с флагом усечения true. По строкам 8216–8302 патча при переходе из mchar лишние символы отсекаются и при присваивании. Самоприведение mvarchar при переполнении сохраняет прежнюю ошибку.

Ядро не менялось. В `backend/parser/parse_target/src/lib.rs` при присваивании используется COERCION_ASSIGNMENT. В `backend/parser/coerce/src/lib.rs` функции find_coercion_pathway и build_coercion_expression находят неявное приведение и передают ширину назначения и признак явного вызова.

## SQL-проверки

На двух изолированных кластерах без сети и рабочих томов проверены установка недостающих объектов в существующую 2.2.2 и чистая установка. Для второй собран локальный образ `pgrust-dev:m8` из `pgrust-dev:m5` с заменой одного SQL в `/opt/pgrust/bin/share/extension/`. Бинарник прежний.

```sql
CREATE TEMP TABLE m8(c mchar(2), v mvarchar(2));
INSERT INTO m8 DEFAULT VALUES;
UPDATE m8 SET c = 'x'::mvarchar;
UPDATE m8 SET v = 'x'::mchar;
```

Оба UPDATE до изменения дали 42804. На эталоне и после добавления DDL оба дали UPDATE 1, SQLSTATE 00000. Для `'xyz'` в обоих направлениях получено `78007900` (xy). [mchar_cast.sql](../crates/contrib/mchar/sql/mchar_cast.sql) сравнивает SEND с шириной и без неё, пробелы, кириллицу, символ вне BMP, NULL, неявные аргументы функций, явный CAST и форму клиентского UPDATE с синтетическим UUID во временной таблице. Все шесть строк совпали побайтно на обоих вариантах форка и эталоне, в том числе через порт 5455.

При запуске `psql -XqAt -v ON_ERROR_STOP=1` на чистой установке с mchar, fasttrun и fulleq и на эталоне совпали все 79 строк пяти файлов. В mchar_cast их 6, mvarchar_in 12, mvarchar_max 5, mvarchar_ne 2 и fulleq 54. Тесты всего workspace не запускались.

## Рабочая ИБ и вход

По согласованию с координатором в 07:50:37 в `ib_m5` (регистрация `pgrust_m5`) применён следующий SQL. В одной транзакции создано пять объектов. Установленная версия осталась 2.2.2. Перезапуска, ручных изменений прикладных таблиц и завершения сеансов не было.

```sql
BEGIN;
SET LOCAL search_path = public, pg_catalog;
-- Fixed values already include their padding in the shared UTF-16LE layout.
CREATE FUNCTION mvarchar_mchar(mvarchar, integer, boolean) RETURNS mchar
  AS '$libdir/mchar', 'mchar' LANGUAGE C IMMUTABLE STRICT;
CREATE CAST (mvarchar AS mchar) WITH FUNCTION mvarchar_mchar(mvarchar, integer, boolean) AS IMPLICIT;

-- Unlike mvarchar self-coercion, 1C truncates mchar even on assignment.
CREATE FUNCTION mchar_mvarchar_impl(mchar, integer, boolean) RETURNS mvarchar
  AS '$libdir/mchar', 'mvarchar' LANGUAGE C IMMUTABLE STRICT;
CREATE FUNCTION mchar_mvarchar(mchar, integer, boolean) RETURNS mvarchar
  LANGUAGE SQL IMMUTABLE STRICT
  RETURN mchar_mvarchar_impl($1, $2, true);
CREATE CAST (mchar AS mvarchar) WITH FUNCTION mchar_mvarchar(mchar, integer, boolean) AS IMPLICIT;
ALTER EXTENSION mchar ADD FUNCTION mvarchar_mchar(mvarchar, integer, boolean);
ALTER EXTENSION mchar ADD FUNCTION mchar_mvarchar_impl(mchar, integer, boolean);
ALTER EXTENSION mchar ADD FUNCTION mchar_mvarchar(mchar, integer, boolean);
ALTER EXTENSION mchar ADD CAST (mvarchar AS mchar);
ALTER EXTENSION mchar ADD CAST (mchar AS mvarchar);
SELECT castsource::regtype,casttarget::regtype,castcontext,castmethod,castfunc::regprocedure FROM pg_cast WHERE castsource IN ('mchar'::regtype,'mvarchar'::regtype) AND casttarget IN ('mchar'::regtype,'mvarchar'::regtype) ORDER BY 1,2;
COMMIT;
```

В отдельном соединении по `pg_depend` подтверждено членство всех пяти объектов в mchar. Повторный запуск mchar_cast в ib_m5 с именем временной таблицы `m8_synthetic_const2018` вместо `_Const2018` и ROLLBACK дал те же шесть строк. В отдельной пробе с `WITH INOUT` на изолированном кластере присваивание `'xyz'::mchar` в mvarchar(2) дало XX000. Установленный вариант `WITH FUNCTION` совпал с эталоном и вернул xy.

**Для новых БД в репозиторий уже внесены** три функции `mvarchar_mchar`, `mchar_mvarchar_impl`, `mchar_mvarchar` и оба `CREATE CAST … WITH FUNCTION … AS IMPLICIT`. При CREATE EXTENSION библиотека задаётся через `MODULE_PATHNAME`, членство объектов регистрируется автоматически. Старый образ m5 и уже установленные в других БД копии расширения не обновлялись. Для них одной замены файла недостаточно. Перед применением DDL нужно проверить отсутствие этих объектов и совместимость формата данных с pgrust.

### Проверка тонким клиентом

В 07:50:49 запущен `/opt/1cv8/8.3.27.2490/1cv8c ENTERPRISE /S192.168.2.139:1541/pgrust_m5` с указанием пользователя ИБ, отключёнными стартовыми диалогами и сообщениями, `/Out` и `/DumpResult`. С 07:50:49 до 07:51:35 действовала настройка `ALTER DATABASE ib_m5 SET log_statement = 'mod'`, затем выполнен `ALTER DATABASE ib_m5 RESET log_statement`. Для новых соединений SHOW показал до, во время и после проверки соответственно none, mod, none. В pg_db_role_setting число записей с этой настройкой изменилось 0 → 1 → 0. log_parameter_max_length во всех проверках равен 0. RESET распространяется на новые подключения. Уже открытые соединения могут сохранить mod до переподключения.

В журнале pgrust-m5 видны следующие действия 1С, PID базы 1899. Значения литералов опущены. Счётчики pg_stat_user_tables для 1 506 таблиц public сопоставлены в 07:50:38 и 07:51:52.

| Время | Операция из журнала | Изменение счётчиков |
|---|---|---|
| 07:51:04.157–04.225 | Создание и заполнение временной pg_temp.tt1 | Вне public |
| 07:51:12.653 | UPDATE _Const2018 SET _Fld2019 = '…'::mvarchar | 1 обновление |
| 07:51:12.799 | UPDATE _Const2245 SET _Fld2246 = '…'::bytea | 1 обновление |
| 07:51:12.856 | DELETE FROM Params WHERE FileName = $1 | Нет прироста удалений |
| 07:51:13.376 | INSERT INTO _InfoRg5508 | 1 вставка |
| 07:51:14.276–14.286 | DELETE FROM _InfoRg3563 и INSERT INTO _InfoRg3563 | 1 удаление и 1 вставка |

Журнал фиксирует команды, счётчики отражают операции по всей БД и сами по себе не доказывают COMMIT. При контрольном чтении у единственной строки _Const2018 с _Fld243 = 0 длина _Fld2019 составила 36. Остальные таблицы public не показали изменения счётчиков вставки, обновления и удаления.

**Вход принят по критерию M8.** С 07:50:37 до 07:53:14 новых 42804 и 42883 в журнале pgrust-m5 нет. В 07:53:13 процесс 82296 продолжал работать, `/tmp/m8.tJxKRM/client.out` пуст. По указанию координатора клиент оставлен открытым для пользователя. Код завершения и DumpResult пока отсутствуют. Основное окно визуально не проверено. Два временных контейнера SQL-проверок остановлены и удалены.

## Изменения и план коммитов

1. Включить изменения `crates/contrib/mchar/extension/mchar--2.2.2.sql` и новый `crates/contrib/mchar/sql/mchar_cast.sql` в коммит mchar вместе с ранее подготовленными файлами расширения.
2. Добавить `docs/1c-m8-report.md` к отчётам приёмки.

Коммитов и push нет.
