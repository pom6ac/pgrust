# Как в CI проекта cicd запускаются юнит-тесты 1С

Источник: репозиторий `mkk/1c-projects/cicd`, ветка `feature/UMFO-15127` (только чтение).
Цель документа — дать точные команды, по которым можно повторить прогон юнит-тестов
конфигурации MKK против локального стенда 1С 8.3.27.2490 и базы `pgrust_m5` на pgrust.

Секреты в документе не приводятся. Везде, где CI берёт значение из Vault, стоит заглушка
`<IB_USER>`, `<IB_PASSWORD>`, `<UC_CODE>` и т.п.

## Кратко

- Единственный механизм юнит-тестов в cicd — **YaxUnit** через `1cv8c ENTERPRISE /C "RunUnitTests=<settings.json>"`.
  Ни `/RunAllTests`, ни xUnit-подобных фреймворков, ни DESIGNER-варианта юнит-тестов в репозитории нет.
- В **трёх** пайплайнах из шести тесты идут на **файловой** эталонной базе (`/F$MKK_TEMPLATE_BASE_DIR`)
  под автономным сервером `ibsrv` (порт 8314, HTTP-шлюз): `merge-request-templateib`, `develop-templateib`, `staging`.
- В **остальных трёх** — на **серверной** базе (`/S`): `environment` (там `MKK_IBCONNECTION` не
  переопределяется и остаётся дефолтом `/S$MKK_DB_HOST/$MKK_DB_NAME`, `pipelines/variables.yml:49`)
  и оба `*-feature-base` (там `MKK_IBCONNECTION` вычисляет шаг `set_feature_base_env`).
  Это ближайший аналог нашего стенда, и именно эти команды надо брать за основу.
- СУБД в cicd — только **MSSQLServer** (жёстко зашито в трёх местах). Поддержки PostgreSQL
  в cicd нет: подготовить базу на pgrust скриптами cicd нельзя, но прогнать тесты на уже
  готовой ИБ — можно, потому что тестовая команда СУБД не упоминает.

## Таблица джоб

Шаблон прогона один — `.mkk-unit-tests` (`templates/tests.yml:66-118`). Все джобы ниже
расширяют его и отличаются файлом настроек, логом и джобой-предшественником.

| Джоба | Стадия | Файл:строки | Образ | Что делает |
|---|---|---|---|---|
| `.mkk-unit-tests` (шаблон) | — | `templates/tests.yml:66-118` | `$MKK_IMAGE_1C_TESTS` = `gitlab-registry.ozon.ru/docker/1c:base-tools-8.3.27.1859-2025.1.4_15` (`pipelines/variables.yml:188`) | Ставит `MKK_TEST_SETTINGS_FILE=$MKK_UNIT_TEST_SETTINGS_FILE` (дефолт `./tools/unitSettings.json`, `variables.yml:172`), лог `./out/unit.log`, `MKK_COMPILE_UTILITY=ibcmd`, `MKK_USE_COVERAGE=0`, `MKK_COLLECT_COVERAGE=1`. Для `/F`: собирает файловую базу из DT (`build_template_ib_from_dt`), затем `run_unit_tests_ibsrv` |
| `(ob_1c) mr unit-tests` | `e2e` | `pipelines/merge-request-templateib.yml:124-137` (правила `:43-53`) | `$MKK_IMAGE_1C_TESTS` | YaxUnit, тег `unit`, на эталонной файловой базе после `mr update template ib` (объекты фичи долиты) |
| `(ob_1c) mr smoke-tests` | `e2e` | `pipelines/merge-request-templateib.yml:106-122` | `$MKK_IMAGE_1C_TESTS` | то же, но `MKK_TEST_SETTINGS_FILE=$MKK_SMOKE_TEST_SETTINGS_FILE` (тег не фильтруется, расширение `ДымовыеТесты`), `MKK_COLLECT_COVERAGE: 0` |
| `(ob_1c) mr component-tests` | `e2e` | `pipelines/merge-request-templateib.yml:139-154` | `$MKK_IMAGE_1C_TESTS` | то же, `MKK_COMPONENT_TEST_SETTINGS_FILE` (тег `component`), лог `./out/component.log` |
| `(ob_1c) mr vanessa-tests` | `e2e` | `pipelines/merge-request-templateib.yml:156-169` | `$MKK_IMAGE_1C_ENVIRONMENT` (тот же тег образа) | сценарные UI-тесты Vanessa Automation, не YaxUnit |
| `mr collect-coverage` | `e2e` | `pipelines/merge-request-templateib.yml:171-191` | `$MKK_IMAGE_1C_TESTS` | сводит покрытие из артефактов тестовых джоб |
| `mr send-report` | `post-deploy` | `pipelines/merge-request-templateib.yml:193-213` | `$MKK_IMAGE_1C_COMPILE` | allure-отчёт + сводка в Chatzone |
| `(ob_1c) dev unit-tests` / `smoke-tests` / `component-tests` | `e2e` | `pipelines/develop-templateib.yml:202-212` / `:186-200` / `:215-227` | `$MKK_IMAGE_1C_TESTS` | те же прогоны на develop, предшественник — `dev migrate data template ib` |
| `(ob_1c) stg unit-tests` / `smoke-tests` / `component-tests` | `e2e` | `pipelines/staging.yml:545-563` / `:523-543` / `:564-583` | `$MKK_IMAGE_1C_TESTS` | те же прогоны на release-ветке, предшественник — `stg update handlers template ib` |
| `(ob_1c) environment unit-tests` / `smoke-tests` / `component-tests` | `e2e` | `pipelines/environment.yml:299-314` / `:279-297` / `:316-333` | `$MKK_IMAGE_1C_TESTS` | **единственный случай с серверной базой**: `MKK_IBCONNECTION` не переопределён → `/S$MKK_DB_HOST/$MKK_DB_NAME`. Предшественник — `environment unlock session on_success` |
| `(ob_1c) mr unit-tests` (feature-base) | `e2e` | `pipelines/merge-request-feature-base.yml:280-298` | `$MKK_IMAGE_1C_TESTS` | прогон на **серверной** короткоживущей базе: `set_feature_base_env` выставляет `MKK_IBCONNECTION=/S{host}/{db}_feature_<ветка>`, пользователь тестов — `MKK_TEST_USER: "ci-bot-unit"` |
| `(ob_1c) dev unit-tests` (feature-base) | `e2e` | `pipelines/develop-feature-base.yml:266-284` | `$MKK_IMAGE_1C_TESTS` | то же на develop, суффикс базы `develop_${CI_PIPELINE_ID}`, тот же `MKK_TEST_USER: "ci-bot-unit"` |

Включение: `MKK_USE_UNIT_TESTS=1` (`pipelines/variables.yml:139`, дефолт `0`), плюс флаг пайплайна
(`MKK_USE_MR_TESTS`, `MKK_USE_STG_TESTS`, `MKK_RUN_TESTS_ON_ENVIRONMENT`, …). Все тестовые джобы
объявлены с `allow_failure: true`.

## Точные команды

### 1. Файловая база: автономный сервер `ibsrv`

`templates/python_lib/ibsrv.py:18-26`, запускается из `run_unit_tests_ibsrv.py:53-64`:

```sh
ibsrv --enable-http-gate --schedule-jobs="allow" --database-path="/abs/path/build/ib" --log-data="/abs/path/build/ib/1Cv8Log"
```

- `--debug=http` добавляется только при `MKK_USE_COVERAGE=1`; в тестовых джобах покрытие выключено.
- `--schedule-jobs` берётся из `MKK_SHEDULE_JOBS_ON_IBSRV` (дефолт `allow`, `pipelines/variables.yml:167`).
- Каталог базы — `MKK_TEMPLATE_BASE_DIR` (дефолт `./build/ib`, `pipelines/variables.yml:55`), каталог журнала — `<база>/1Cv8Log`.
- Скрипт ждёт 30 секунд после старта (`run_unit_tests_ibsrv.py:62`).

### 2. Сеанс юнит-тестов (общая команда для `/F` и `/S`)

Собирается в `templates/python_lib/platform_1cv8.py:107-130` и вызывается из
`templates/python_lib/yaxunit_test_runner.py:62-70` с `additional_flags="/UseHwLicenses-"`,
`command_string="RunUnitTests=<settings>"`, `need_auth=True`, `raise_exception=False`.

Шаблон строки (как в коде):

```sh
"${MKK_CLIENT_1C}" ENTERPRISE /IBConnectionString <conn> <auth> /DisableStartupDialogs /DisableStartupMessages /AllowExecuteScheduledJobs -Off /UseHwLicenses- /C "RunUnitTests=<settings.json>" <uc> /Out <log>
```

Для **серверной** базы (`/S`, как в `environment`-пайплайне) — готовая строка для стенда
`192.168.2.139:1541`, база `pgrust_m5`:

```sh
/opt/1cv8/x86_64/8.3.27.2490/1cv8c ENTERPRISE /IBConnectionString "Srvr=""192.168.2.139:1541"";Ref=""pgrust_m5"";" /N<IB_USER> /P<IB_PASSWORD> /DisableStartupDialogs /DisableStartupMessages /AllowExecuteScheduledJobs -Off /UseHwLicenses- /C "RunUnitTests=./tools/unitSettings.json" /Out ./out/unit.log
```

В `*-feature-base` та же команда, но строка соединения вычисляется шагом `set_feature_base_env`
(`templates/deploy/set_feature_base_env.py:17-18`): `MKK_IBCONNECTION=/S{host}/{db}_{суффикс}`
(суффикс — имя ветки или `develop_<pipeline id>`), а пользователь ИБ задан джобой:
`MKK_TEST_USER: "ci-bot-unit"` (`pipelines/merge-request-feature-base.yml:293`,
`pipelines/develop-feature-base.yml:280`). Это готовая схема «отдельный пользователь для тестов» —
её и стоит повторить на стенде.

Для **файловой** базы (`/F` + `ibsrv`) — соединение через HTTP-шлюз автономного сервера
(`run_unit_tests_ibsrv.py:57`):

```sh
/opt/1cv8/x86_64/8.3.27.2490/1cv8c ENTERPRISE /IBConnectionString "ws=""http://127.0.0.1:8314"";" /N<IB_USER> /P<IB_PASSWORD> /DisableStartupDialogs /DisableStartupMessages /AllowExecuteScheduledJobs -Off /UseHwLicenses- /C "RunUnitTests=./tools/unitSettings.json" /Out ./out/unit.log
```

Пояснения к параметрам:

| Параметр | Откуда | Обязательность |
|---|---|---|
| `/IBConnectionString "Srvr=..;Ref=..;"` | `common.py:38-46` (из `MKK_IBCONNECTION=/S<host>/<base>`) | для `/S` обязателен |
| `/IBConnectionString "ws=""http://127.0.0.1:8314"";"` | `run_unit_tests_ibsrv.py:57` (жёстко зашито) | для `/F`-прогона вместо `/F`-строки |
| `/N<user> /P<password>` | `common.py:61-68` (`MKK_DB_USERNAME`/`MKK_DB_PASSWORD`, переопределяются `MKK_TEST_USER` в `run_unit_tests_ibsrv.py:47-51`) | передаётся всегда (`need_auth=True`); если пользователь не задан, уходит голый `/N` |
| `/DisableStartupDialogs /DisableStartupMessages` | `platform_1cv8.py:126` | да, иначе будут модальные окна |
| `/AllowExecuteScheduledJobs -Off` | `platform_1cv8.py:126` | да: на время тестов регламентные задания выключены |
| `/UseHwLicenses-` | `yaxunit_test_runner.py:65` | в CI — да (лицензии сетевые, см. `tools/nethasp.ini`); локально при аппаратном ключе параметр можно не передавать |
| `/C "RunUnitTests=<settings>"` | `yaxunit_test_runner.py:66` | да, это и есть запуск YaxUnit |
| `/UC <code>` | `platform_1cv8.py:722-728`, дефолт `123` (`variables.yml:219`) | если база заблокирована пайплайном; на нашем стенде можно не передавать |
| `/Out <log>` | `yaxunit_test_runner.py:68`, дефолт `./out/unit.log` (`templates/tests.yml:78`) | да: по этому файлу проверяется результат |

### 3. Файл настроек YaxUnit

Дефолт — `./tools/unitSettings.json` проекта (`pipelines/variables.yml:172`). Полное содержимое
(из репозитория cicd, `tools/unitSettings.json`; у потребителя файл свой):

```json
{
  "reports": [
    {"format": "jUnit", "path": "out\\unit.xml"},
    {"format": "allure", "path": "out\\allure"}
  ],
  "closeAfterTests": true,
  "filter": {
    "extensions": ["YAXUNIT"],
    "tags": ["unit"]
  },
  "logging": {"file": "out\\unit.log", "level": "info", "console": true},
  "exitCode": "out\\unitStatus.log"
}
```

Что делает CI перед запуском (`run_unit_tests_ibsrv.py:101-106`):

- скачивает файл настроек из GitLab-репозитория проекта (`download_file_from_repo`, `MKK_PIPELINE_API_TOKEN` + `CI_COMMIT_SHA`);
- правит `path` у отчёта `allure` на абсолютный путь `MKK_ALLURE_RESULTS_DIR` (`yaxunit_settings.py:81-95`);
- добавляет `settings.skipped_tests` из OptiQA, если задан `CI_OPTIQA_PROJECT_ID` (`yaxunit_settings.py:13-48`).

### 4. Подготовка ИБ до тестов (что делает CI)

Файловая база из DT (`templates/build/build_template_ib_from_dt.py`, при `MKK_COMPILE_UTILITY=ibcmd`):

```sh
ibcmd infobase create --db-path="/abs/path/build/ib"
ibcmd infobase restore --db-path="/abs/path/build/ib" --force --session-terminate-message="Загрузка DT" "/abs/path/build/ib/1cv8.dt"
```

Долив объектов фичи в эталон перед MR-тестами (`templates/deploy/update_template_base_ibcmd.py`):

```sh
ibcmd infobase config import --db-path="/abs/path/build/ib" --extension=YAXUNIT "/abs/path/conf_src/cfe/yaxunit"
ibcmd infobase config apply --db-path="/abs/path/build/ib" --force --dynamic=disable --session-terminate=force
ibcmd infobase config apply --db-path="/abs/path/build/ib" --force --dynamic=disable --session-terminate=force --extension=YAXUNIT
ibcmd infobase dump --db-path="/abs/path/build/ib" "/abs/path/build/ib/1cv8.dt"
```

Те же действия платформой (вариант `platform`, `templates/python_lib/platform_1cv8.py`):
`/LoadCfg`, `/LoadConfigFromFiles`, `/UpdateDBCfg -Dynamic- -v1`, для расширений — с `-Extension <Имя>`.
Полная сборка эталонки (`build_template_ib.py`) дополнительно грузит CF основной конфигурации,
все CFE из `project_variables.json`, обработчики обновления (`.epf`) и выгружает DT.

### 5. Проверка результата (критерии успеха)

По коду `templates/python_lib/yaxunit_test_runner.py:76-110`:

1. Файла лога `MKK_TEST_LOG_FILE` нет → `FileNotFoundError`.
2. В логе есть строка, содержащая `[err]` (в нижнем регистре) → `RuntimeError("Ошибка в файле логов, тесты провалены.")`.
   Проверка лога идёт **раньше** проверки статуса.
3. Файл из ключа `exitCode` настроек (`out\unitStatus.log` → нормализуется в `out/unitStatus.log`,
   `yaxunit_settings.py:51-59`): нет файла → падение; в содержимом встречается символ `0` → успех, иначе падение.
4. GitLab получает junit `out/unit.xml` (`templates/tests.yml:93`), allure — сырые результаты из `MKK_ALLURE_RESULTS_DIR` (`./out/allure`).
5. Код возврата клиента 1С критерием **не** является: сеанс вызывается с `raise_exception=False` (`yaxunit_test_runner.py:69`).

## Как повторить локально на серверной ИБ pgrust_m5

Шаги — по образцу `(ob_1c) environment unit-tests` (`pipelines/environment.yml:299-314`), но без CI-обвязки.

**0. Предусловия**

- Клиент и сервер 1С одной сборки: на стенде клиент/`ibcmd` — `/opt/1cv8/x86_64/8.3.27.2490/`
  (см. `docs/1c-m5-report.md:78`), сервер 8.3.27.2490. Образ CI — 8.3.27.**1859**, это другой билд;
  расхождение билдов попадает в список ошибок `_check_error` как «различаются версии клиента и сервера»
  (`platform_1cv8.py:756-757`).
- База `pgrust_m5` зарегистрирована на кластере (`/S 192.168.2.139:1541/pgrust_m5`), конфигурация MKK загружена из DT.
- В базе должен быть **загружен и применён** встроенный фреймворк YaxUnit: фильтр настроек ищет
  расширение с именем `YAXUNIT` (`tools/unitSettings.json`, `filter.extensions`), у потребителя оно
  приходит из `cfe/yaxunit/yaxunit.cfe` (`project_variables.json:20-29`) и грузится в эталонку
  (`build_template_ib.py:52-70`). В DT продакшн-подобной конфигурации этого расширения может не быть — тогда тестов не будет.
- Тестовые файлы настроек YaxUnit взять из репозитория конфигурации MKK (`tools/unitSettings.json`),
  а не из `pgrust`.

**1. Разложить файлы**

```sh
mkdir -p ./out
cp <repo-MKK>/tools/unitSettings.json ./tools/unitSettings.json
```

Пути в файле оставить как есть: CI-раннер находит статус-файл по `out/unitStatus.log`
(скрипт нормализует `\` → `/`, `yaxunit_settings.py:59`), значит YaxUnit на Linux сам разворачивает
обратные слэши в относительных путях. Если статус-файл не появился — переписать `path`, `logging.file`
и `exitCode` на прямые слэши (`out/unit.xml`, `out/unit.log`, `out/unitStatus.log`).

**2. (однократно) Проверить/загрузить расширение YAXUNIT**

Проверка — по появлению статус-файла и отчёта после прогона. Загрузка, если расширения в базе нет
(команды из `platform_1cv8.py:424-447`, `:638-662`, с авторизацией):

```sh
/opt/1cv8/x86_64/8.3.27.2490/1cv8 DESIGNER /IBConnectionString "Srvr=""192.168.2.139:1541"";Ref=""pgrust_m5"";" /N<IB_USER> /P<IB_PASSWORD> /DisableStartupDialogs /DisableStartupMessages /LoadCfg /abs/path/yaxunit.cfe -Extension YAXUNIT /Out ./load_cfe.log
/opt/1cv8/x86_64/8.3.27.2490/1cv8 DESIGNER /IBConnectionString "Srvr=""192.168.2.139:1541"";Ref=""pgrust_m5"";" /N<IB_USER> /P<IB_PASSWORD> /DisableStartupDialogs /DisableStartupMessages /UpdateDBCfg -Dynamic- -v1 -Extension YAXUNIT /Out ./update_cfe.log
```

`-v1` — из `MKK_UPDATE_TYPE` (`variables.yml:220`); при незаблокированной базе `/UC` не нужен.

**3. Прогнать тесты**

```sh
/opt/1cv8/x86_64/8.3.27.2490/1cv8c ENTERPRISE /IBConnectionString "Srvr=""192.168.2.139:1541"";Ref=""pgrust_m5"";" /N<IB_USER> /P<IB_PASSWORD> /DisableStartupDialogs /DisableStartupMessages /AllowExecuteScheduledJobs -Off /UseHwLicenses- /C "RunUnitTests=./tools/unitSettings.json" /Out ./out/unit.log
```

Если база заблокирована (в CI так бывает до `unlock session`), добавить `/UC 123` перед `/Out`
(код — `variables.yml:219`).

**4. Проверить результат**

```sh
echo "exit=$?"
grep -in "\[err" ./out/unit.log          # пусто = ошибок в логе нет
cat ./out/unitStatus.log                  # 0 = успех, 1 = есть падения
ls -l ./out/unit.xml ./out/allure         # junit и сырые результаты allure
cat ./out/load_cfe.log ./out/update_cfe.log
```

Успех = лог без `[err]`, `unitStatus.log` содержит `0`, есть `out/unit.xml`. Падение по существу
(не по инфраструктуре) видно в `out/unit.log` и в junit; инфраструктурные проблемы 1С — в `/Out`-логе
(`Authentication in the infobase is required`, `не обнаружено свободной лицензии!`, ошибки обмена
с сервером 1С) и в журнале регистрации `<база>/1Cv8Log` / серверном ТЖ.

**5. Таймауты и ретраи**

В CI: `RUNNER_SCRIPT_TIMEOUT: 60m`, `timeout: 1h10m` (`templates/tests.yml:82-84`); при нехватке
лицензий — до 3 ретраев с паузой 300 с (`MKK_RETRY_LIC_1C_MAX_COUNT`/`_SLEEP_SECOND`,
`platform_1cv8.py:777-800`). Локально ретраи делает сам вызывающий, cicd-код их не добавит.

## Что неприменимо вне CI и чем заменить

| В CI | Зачем | Локально |
|---|---|---|
| `curl` + `vault_get_secret` в `before_script` (`templates/common.yml:9-18`) | `MKK_DB_USERNAME`, `MKK_DB_PASSWORD`, `MKK_CLUSTER_ADMIN/PWD`, `MKK_SQL_ADMIN/PWD`, `MKK_PIPELINE_API_TOKEN` | свои учётные данные ИБ/кластера; Vault не нужен |
| `git clone` cicd и `gitlab-ci-token` (`common.yml:19-24`, `:113-116`) | скрипты `cicd.templates.*` | клон cicd рядом (или запуск команд вручную, без python-обёрток) |
| `download_file_from_repo(MKK_TEST_SETTINGS_FILE)` (`run_unit_tests_ibsrv.py:101`, `gitlab_api.py:207-245`) | скачать `tools/unitSettings.json` из репозитория проекта по `CI_COMMIT_SHA` | файл уже лежит локально; этот шаг просто не выполняется |
| `CI_OPTIQA_PROJECT_ID` + `get_branch_name` (`run_unit_tests_ibsrv.py:83-99`) | список пропускаемых тестов из OptiQA | не задавать (пусто) — список пропуска пустой |
| Сбор покрытия `Coverage41C`, `MKK_USE_COVERAGE`/`MKK_COLLECT_COVERAGE` (`run_unit_tests_ibsrv.py:66-81`) | покрытие в Sonar | в тестовых джобах выключено (`MKK_USE_COVERAGE: 0`); локально не нужно |
| `allure_upload`, `send_report`, Mattermost/Chatzone, bozallure (`templates/tests.yml:120-136`) | отчёты и уведомления | не нужно |
| `tests/nethasp.ini` + `sudo cp` в `/opt/1cv8/conf` (`common.yml:29-39`, `MKK_REPLACE_NETHASP`) | сетевой ключ HASP в поде | лицензирование стенда своё; `/UseHwLicenses-` при аппаратном ключе убрать |
| Ресурсы k8s, `Xvfb`/`openbox`/автоскриншоты (`common.yml:65-75`, `:86-90`) | для UI-тестов и виртуального дисплея | юнит-тестам не нужны (в шаблоне они подключены ради Vanessa) |
| `check_teamlead_approve` в `script` джоб | пропуск тестов по аппруву тимлида | не нужно |
| `ibsrv` и `build_template_ib_from_dt` | только путь `/F` | для серверной базы не нужны |
| Жизненный цикл feature-базы: `create_feature_base`, `delete_feature_base`, `set_feature_base_env` | короткоживущая копия серверной базы на каждый пайплайн | база `pgrust_m5` уже есть; строка соединения берётся из неё напрямую |
| `ibcmd` | сборка/долив объектов в файловую базу | к серверной базе неприменим (см. ниже) |
| Кэш `templateIB.*` в GitLab | готовая эталонка между джобами | не нужно: база уже есть |

## Требования к СУБД и грабли, которые могут влиять на стенд

1. **PostgreSQL в cicd не поддержан.** `DBMS=MSSQLServer` зашит в трёх местах:
   `CREATEINFOBASE … DBMS=MSSQLServer` (`platform_1cv8.py:41-48`), `--dbms=MSSQLServer` в `ibcmd`
   (`ibcmd.py:305-307`), `rac infobase create --dbms=MSSQLServer` (`cluster_1cv8.py:126`).
   `ibcmd.create_base` вообще отказывается создавать серверные базы (`ibcmd.py:13-14`).
   Вывод: cicd умеет готовить только файловые базы и MSSQL; на pgrust базу надо готовить своими средствами,
   а из cicd брать только тестовое подключение.
2. **Тестовый сеанс всегда с выключенными регламентными заданиями** — `/AllowExecuteScheduledJobs -Off`
   (`platform_1cv8.py:126`). На стенде ИБ зарегистрирована с `--scheduled-jobs-deny=on`
   (`docs/1c-m5-report.md:86`) — это согласовано, конфликта не будет.
3. **Файловый путь стартует `ibsrv` с `--schedule-jobs="allow"`** (`ibsrv.py:22`, `variables.yml:167`) —
   на серверном стенде этот этап отсутствует, источник расхождений только для `/F`.
4. **Расширения.** YaxUnit ищет расширение `YAXUNIT`; применение расширения требует монопольного
   обновления: `ibcmd … --dynamic=disable --session-terminate=force` (`ibcmd.py:162`, `:268`),
   платформа — `-Dynamic-` и при блокировке `/UC` (`platform_1cv8.py:405`, `:655`). На pgrust это
   отдельная точка риска: `UpdateDBCfg` расширения — это DDL по таблицам, а не только чтение.
5. **Блокировки сеансов.** В environment-пайплайне тесты зависят от `environment unlock session on_success`
   (`pipelines/environment.yml:234-246`, шаблон `.mkk-unlock-sessions` `templates/deploy.yml:279-295`).
   Если база заблокирована (sessions-deny / lockmessage), без `/UC <код>` клиент не подключится.
6. **Права пользователя ИБ.** Сеанс всегда передаёт `/N<user> /P<password>` (`need_auth=True`), значения —
   из `MKK_DB_USERNAME`/`MKK_DB_PASSWORD` (или `MKK_TEST_USER`). Пользователь должен быть в состоянии
   выполнить тесты: открыть формы/справочники, писать в базу. Тесты с тегом `component` исполняются
   **вне транзакции** (`templates/tests.md:51`) — они оставляют данные в базе.
7. **Локаль/кодировка.** CI-опыт к pgrust не переносится: требования к `datcollate`/`locale.inf` в cicd
   нигде не описаны. Для импорта DT на pgrust требование локали не подтверждено (`docs/1c-m5-report.md:24,96`),
   для прогона тестов — тем более не проверено.
8. **Версия платформы.** Образ CI — 8.3.27.1859 (`variables.yml:188`), стенд — 8.3.27.2490. Клиент должен
   совпадать с сервером по билду; `_check_error` считает ошибкой строки «несоответствие версий клиента
   и сервера»/«различаются версии клиента и сервера» (`platform_1cv8.py:756-757`).
9. **Молчаливые условия успеха.** Статус-файл считается успешным по вхождению символа `0` в любом месте
   (`yaxunit_test_runner.py:106`) — известный дефект UMFO-14961; `10` тоже даст «успех».
   Пустой прогон (фильтр ничего не отобрал) может дать `0` — доверять только junit и логу.
10. **Скачивание настроек в CI падает без токена** (`gitlab_api.py:211-212`), а сетевые исключения
    перевыбрасываются с `raise e(...)` (`gitlab_api.py:232-233`, UMFO-14908) — локально неактуально,
    но объясняет, почему нельзя «просто запустить» пайплайн без переменных.

## Что не найдено / не проверено

**Не найдено**

- Строки `license-distribution` в cicd нет (grep по репозиторию пуст). Ограничений по распространению
  лицензий в cicd не описано; лицензирование — только сетевой ключ `tools/nethasp.ini` и ретраи
  по «не обнаружено свободной лицензии!».
- Нет `/RunAllTests`, нет запуска юнит-тестов через `DESIGNER`, нет xUnit-подобных фреймворков.
  Единственный путь — `ENTERPRISE /C "RunUnitTests=…"` (YaxUnit).
- Нет ни одной джобы, которая запускала бы юнит-тесты на PostgreSQL (или вообще на не-MSSQL серверной базе).
  Серверные базы в тестах есть (environment и `*-feature-base`), но СУБД у них MSSQL.

**Не проверено**

- Содержимое образа `gitlab-registry.ozon.ru/docker/1c:base-tools-8.3.27.1859-2025.1.4_15`:
  что `ibsrv`, `ibcmd`, `1cv8`, `1cv8c`, `rac` реально есть в `PATH`/по указанным путям. Вывод сделан
  по коду и переменным (`variables.yml:216-218`, `ibsrv.py:19`, `ibcmd.py:33`), не по образу.
- Как именно YaxUnit трактует Windows-разделители `out\unit.xml` в настройках на Linux. Косвенный
  признак нормализации — CI находит статус-файл `out/unitStatus.log`; junit-путь скрипт не нормализует.
- Входит ли расширение `YAXUNIT` в DT, загруженный на `pgrust_m5`; версия форка YaxUnit на стенде
  и поддержка тега `component` локально.
- Фактические артефакты и логи джоб в GitLab: пайплайны не запускались, репозиторий только читался.
- Поведение `ibsrv`/`UpdateDBCfg` на pgrust (DDL расширений, блокировки) — на стенде не проверялось.
