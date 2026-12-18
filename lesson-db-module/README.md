# lesson-db-module: універсальний Terraform-модуль `rds` (RDS або Aurora)

Модуль `modules/rds` створює **звичайну RDS-базу** (PostgreSQL, MySQL, MariaDB) або **Aurora-кластер** залежно від одного прапорця `use_aurora`. В обох режимах він сам створює DB Subnet Group, Security Group і Parameter Group. Регіон `us-west-2`.

Модуль входить у повний проєкт (VPC, ECR, EKS, Jenkins, Argo CD). Усе це лишилося з ДЗ 8-9, а нове в цьому ДЗ лише модуль `rds`.

## Що перевірено і як

| Режим | Перевірка |
|---|---|
| `use_aurora = false` (звичайна RDS) | **Реальний `apply` в AWS**: база `available`, `postgres 17.12`, приватна, зашифрована, параметри застосовані (`max_connections`, `log_statement`, `work_mem` з джерелом `user`), після перевірки `destroy` |
| `use_aurora = true` (Aurora) | `terraform validate` і `terraform plan` (27 ресурсів, жодного `aws_db_instance`). **Реальний `apply` не виконано**: акаунт на безкоштовному плані AWS, який відхиляє Aurora-кластер без `WithExpressConfiguration` (`FreeTierRestrictionError`). Див. розділ «Безкоштовний план AWS» |

Спільні частини (subnet group, security group, `dynamic`-параметри) пройшли реальний запуск у режимі RDS. Aurora-специфічні ресурси не перевірялись у живому AWS: на платному акаунті це перша перевірка, яку варто виконати.

## Структура проєкту

```
lesson-db-module/
├── main.tf              # провайдери і виклик модулів (у тому числі rds)
├── backend.tf           # бекенд стейту (S3 + DynamoDB)
├── variables.tf         # змінні кореня: db_password, github_token, use_aurora
├── outputs.tf           # виходи, зокрема rds_endpoint
├── Jenkinsfile          # pipeline: Kaniko -> ECR -> оновлення тегу в чарті
├── django/              # код застосунку і Dockerfile
├── charts/django-app/   # приклад чарту (див. розділ про чарт)
└── modules/
    ├── s3-backend/      # S3 + DynamoDB для стейту
    ├── vpc/             # VPC, підмережі, NAT
    ├── ecr/             # репозиторій образів
    ├── eks/             # кластер Kubernetes
    ├── rds/             # <-- модуль цього ДЗ
    │   ├── rds.tf       # звичайна RDS: aws_db_instance + parameter group
    │   ├── aurora.tf    # Aurora: cluster, writer, readers, parameter groups
    │   ├── shared.tf    # спільне: subnet group, security group
    │   ├── variables.tf # змінні з типами, описами й дефолтами
    │   └── outputs.tf
    ├── jenkins/         # Jenkins через Helm
    └── argo_cd/         # Argo CD через Helm
```

## Що створює модуль

| Ресурс | `use_aurora = false` | `use_aurora = true` |
|---|---|---|
| `aws_db_subnet_group.default` | так | так |
| `aws_security_group.rds` | так | так |
| `aws_db_parameter_group.standard` + `aws_db_instance.standard` | так | ні |
| `aws_rds_cluster_parameter_group.aurora` | ні | так |
| `aws_db_parameter_group.aurora` (параметри інстансів) | ні | так |
| `aws_rds_cluster.aurora` | ні | так |
| `aws_rds_cluster_instance.aurora_writer` | ні | так (1) |
| `aws_rds_cluster_instance.aurora_readers` | ні | так (`aurora_replica_count`) |

Перемикач працює через `count = var.use_aurora ? 1 : 0` (і навпаки для звичайної RDS), тому в кожному режимі існує лише потрібний набір ресурсів.

## Приклад використання

Так модуль підключений у `main.tf` цього проєкту:

```hcl
module "rds" {
  source = "./modules/rds"

  name       = "lesson-db-module-db"
  use_aurora = var.use_aurora

  # --- RDS only ---
  engine                     = "postgres"
  engine_version             = "17.12"
  parameter_group_family_rds = "postgres17"

  # --- Aurora only ---
  engine_cluster                = "aurora-postgresql"
  engine_version_cluster        = "17.12"
  parameter_group_family_aurora = "aurora-postgresql17"
  aurora_replica_count          = 1

  # --- Common ---
  # Aurora PostgreSQL has no micro class; the free plan allows only db.t3.micro for RDS
  instance_class          = var.use_aurora ? "db.t3.medium" : "db.t3.micro"
  allocated_storage       = 20
  db_name                 = "myapp"
  username                = "dbadmin"
  password                = var.db_password
  vpc_id                  = module.vpc.vpc_id
  subnet_private_ids      = module.vpc.private_subnets
  subnet_public_ids       = module.vpc.public_subnets
  publicly_accessible     = false
  multi_az                = false
  backup_retention_period = 1

  parameters = {
    max_connections = "200"
    log_statement   = "ddl"
    work_mem        = "4096"
  }

  tags = {
    Environment = "dev"
    Project     = "lesson-db-module"
  }
}
```

Мінімальний виклик (решта значень бере дефолти з таблиці нижче):

```hcl
module "rds" {
  source = "./modules/rds"

  name               = "myapp-db"
  password           = var.db_password
  vpc_id             = module.vpc.vpc_id
  subnet_private_ids = module.vpc.private_subnets
}
```

## Змінні модуля

| Змінна | Тип | Значення за замовчуванням | Опис |
|---|---|---|---|
| `name` | `string` | обов'язкова | Name prefix for the instance or cluster and for all related resources |
| `use_aurora` | `bool` | `false` | true creates an Aurora cluster (writer plus readers), false creates a single RDS instance |
| `engine` | `string` | `"postgres"` | Engine of a standard RDS instance: postgres, mysql or mariadb. Used when use_aurora = false |
| `engine_version` | `string` | `"17.12"` | Engine version of a standard RDS instance. List available ones with aws rds describe-db-engine-versions |
| `parameter_group_family_rds` | `string` | `"postgres17"` | Parameter group family of a standard RDS instance. Must match engine and engine_version, for example postgres17 |
| `engine_cluster` | `string` | `"aurora-postgresql"` | Aurora engine: aurora-postgresql or aurora-mysql. Used when use_aurora = true |
| `engine_version_cluster` | `string` | `"17.12"` | Aurora engine version. Aurora versions differ from the original PostgreSQL releases |
| `parameter_group_family_aurora` | `string` | `"aurora-postgresql17"` | Parameter group family of Aurora. Must match engine_cluster and engine_version_cluster, for example aurora-postgresql17 |
| `aurora_replica_count` | `number` | `1` | Number of Aurora reader instances in addition to the writer |
| `instance_class` | `string` | `"db.t3.medium"` | Instance class of the RDS instance or of every Aurora instance. Aurora PostgreSQL needs db.t3.medium or larger |
| `allocated_storage` | `number` | `20` | Storage in GiB of a standard RDS instance. Ignored by Aurora, its storage grows automatically |
| `db_name` | `string` | `"appdb"` | Name of the database created at start |
| `username` | `string` | `"dbadmin"` | Master username. Reserved words such as admin are not allowed by PostgreSQL |
| `password` | `string` | обов'язкова | Master password, at least 8 characters. Pass it via TF_VAR_ variable of the root module, never commit it (sensitive) |
| `vpc_id` | `string` | обов'язкова | ID of the VPC where the database is placed |
| `subnet_private_ids` | `list(string)` | обов'язкова | Private subnet IDs, at least two in different availability zones. Used when publicly_accessible = false |
| `subnet_public_ids` | `list(string)` | `[]` | Public subnet IDs, at least two in different availability zones. Used when publicly_accessible = true |
| `publicly_accessible` | `bool` | `false` | true makes the database reachable from the internet (public subnets), false keeps it inside the VPC |
| `multi_az` | `bool` | `false` | Standard RDS only: creates a standby in another availability zone. Aurora gets this from readers in other zones |
| `allowed_cidr_blocks` | `list(string)` | `[]` | CIDR blocks allowed to connect to the database port. An empty list allows only the CIDR of the VPC |
| `backup_retention_period` | `number` | `7` | Days to keep automatic backups, 0 disables them |
| `skip_final_snapshot` | `bool` | `true` | true deletes the database without a final snapshot. Keep true for training, set false in production |
| `deletion_protection` | `bool` | `false` | true blocks deletion of the database until it is switched off |
| `parameters` | `map(string)` | `{ max_connections = "200" log_statement = "ddl" work_mem = "4096" }` | Instance-level parameters of the parameter group. Defaults are for PostgreSQL, override them for MySQL. work_mem is in kB |
| `cluster_parameters` | `map(string)` | `{}` | Aurora only: cluster-level parameters, for example rds.force_ssl |
| `tags` | `map(string)` | `{}` | Tags added to all resources of the module |

Дефолти `db.t3.medium` і `17.12` підходять для звичайного платного акаунта. Для безкоштовного плану в кореневому `main.tf` задано `db.t3.micro` і `backup_retention_period = 1` (див. розділ про безкоштовний план).

## Виходи модуля

| Вихід | Опис |
|---|---|
| `endpoint` | Address to connect to: the instance address, or the writer endpoint of the Aurora cluster |
| `reader_endpoint` | Load-balanced endpoint of the Aurora readers, null for a standard RDS instance |
| `port` | Port of the database |
| `db_name` | Name of the database created at start |
| `username` | Master username |
| `security_group_id` | ID of the security group of the database |
| `subnet_group_name` | Name of the DB subnet group |
| `parameter_group_name` | Name of the DB parameter group |

Пароль не виводиться ніде. У кореневому `outputs.tf` ці виходи доступні з префіксом `rds_` (`rds_endpoint`, `rds_reader_endpoint`, `rds_port`, `rds_security_group_id`, `rds_parameter_group_name`).

## Як змінити тип БД, двигун, клас інстансу та інше

**Звичайна RDS чи Aurora.** Прапорець `use_aurora` у модулі, а в корені змінна `use_aurora` (за замовчуванням `false`):

```bash
terraform apply -var use_aurora=true -target=module.vpc -target=module.rds
```

Якщо база вже існує в іншому режимі, Terraform знищить один набір ресурсів і створить інший (дані не переносяться).

**Версія двигуна.** Список доступних версій у регіоні (версії з лекцій можуть бути вже зняті з підтримки):

```bash
aws rds describe-db-engine-versions --engine postgres --region us-west-2 --query 'DBEngineVersions[-8:].[EngineVersion,DBParameterGroupFamily]' --output table
aws rds describe-db-engine-versions --engine aurora-postgresql --region us-west-2 --query 'DBEngineVersions[-8:].[EngineVersion,DBParameterGroupFamily]' --output table
```

Версія і сімейство параметр-групи мають збігатися. Для PostgreSQL 18 це `engine_version = "18.x"` із `parameter_group_family_rds = "postgres18"` (RDS) та `engine_version_cluster = "18.x"` із `parameter_group_family_aurora = "aurora-postgresql18"` (Aurora).

**Двигун.**
- Звичайна RDS: `engine = "postgres"`, `"mysql"` або `"mariadb"`, плюс відповідні `engine_version` і `parameter_group_family_rds` (для MySQL, наприклад, `mysql8.4`).
- Aurora: `engine_cluster = "aurora-postgresql"` або `"aurora-mysql"`, плюс `engine_version_cluster` і `parameter_group_family_aurora`.
- Порт Security Group підбирається автоматично за двигуном (3306 для MySQL і MariaDB, інакше 5432).
- Змінна `parameters` за замовчуванням містить параметри PostgreSQL (`log_statement`, `work_mem`), яких немає в MySQL. Для MySQL задайте свою мапу, наприклад `parameters = { max_connections = "200" }`.

**Клас інстансу.** `instance_class` задає клас для RDS-інстанса або для всіх Aurora-інстансів. Aurora PostgreSQL вимагає `db.t3.medium` чи більше (`micro` недоступний).

**Решта.**
- `multi_az = true`: standby в іншій зоні (лише звичайна RDS; Aurora отримує це від readers).
- `aurora_replica_count`: кількість readers (0 = лише writer).
- `allocated_storage`: GiB для звичайної RDS (Aurora росте сама).
- `publicly_accessible = true`: база стає доступною з інтернету. Тоді обов'язково обмежте `allowed_cidr_blocks`, інакше доступ має лише CIDR самої VPC (за замовчуванням порожній список означає саме це).
- `parameters` і `cluster_parameters`: довільні параметри. Статичні (наприклад `max_connections`) діють після перезавантаження, тому для них `apply_method = "pending-reboot"`.
- `skip_final_snapshot = false` і `deletion_protection = true` для продакшену.

## Як запустити

Потрібні Terraform 1.5+, AWS CLI з робочим входом (`aws sts get-caller-identity`; якщо `aws login` дає 400, спершу увійдіть у консоль AWS в тому ж браузері або скористайтеся `aws login --remote`), `kubectl` і `helm` (лише для повного проєкту).

Секрети передаються змінними середовища й ніде не записуються у файли:

```bash
read -rs TF_VAR_db_password; export TF_VAR_db_password     # 8+ символів, без пробілів і / @ "
read -rs TF_VAR_github_token; export TF_VAR_github_token   # справжній токен потрібен лише для Jenkins і Argo CD
```

### Лише база даних (VPC + RDS)

Це найдешевша перевірка модуля. Якщо Jenkins і Argo CD не потрібні, токен GitHub можна задати формально: `export TF_VAR_github_token=unused` (Terraform вимагає значення змінної, хоча в цьому запуску вона не використовується).

Бакет для стейту створюється самим проєктом, тому перший запуск іде в такому порядку:

```bash
cd lesson-db-module
mv backend.tf backend.tf.off                              # 1. тимчасово вимикаємо бекенд
terraform init
terraform apply -target=module.s3_backend                 # 2. створюємо бакет і таблицю
mv backend.tf.off backend.tf                              # 3. повертаємо бекенд
terraform init -migrate-state                             # 4. переносимо стейт у S3 (yes)
terraform apply -target=module.vpc -target=module.rds     # 5. мережа і база (близько 10 хвилин)
```

Перевірка бази (читання, нічого не змінює):

```bash
aws rds describe-db-instances --db-instance-identifier lesson-db-module-db --region us-west-2 \
  --query 'DBInstances[0].{Status:DBInstanceStatus,Engine:Engine,Version:EngineVersion,Class:DBInstanceClass,Public:PubliclyAccessible,Encrypted:StorageEncrypted,ParamStatus:DBParameterGroups[0].ParameterApplyStatus}' --output table
aws rds describe-db-parameters --db-parameter-group-name lesson-db-module-db-rds-params --region us-west-2 \
  --query "Parameters[?ParameterName=='max_connections' || ParameterName=='log_statement' || ParameterName=='work_mem'].[ParameterName,ParameterValue,Source]" --output table
```

База **приватна** (`publicly_accessible = false`), тому з ноутбука до неї не підключитися. Підключатися можна з Pod-а в EKS або з машини всередині VPC за адресою з виходу `rds_endpoint`.

### Повний проєкт (EKS, Jenkins, Argo CD)

Після кроків 1-4 вище виконайте `terraform plan` і `terraform apply` без `-target`, зі справжнім токеном GitHub. Створюються VPC, ECR, EKS, EBS CSI драйвер, Jenkins, Argo CD, Application `django-app` і база. Детальні кроки перевірки Jenkins job та Argo CD (команди для адрес і паролів, `metrics-server`, скріншоти) лишаються в README гілки `lesson-8-9`, щоб не дублювати їх тут.

**Важливо про перший запуск.** Після чистого `apply` репозиторій ECR порожній, а чарт посилається на тег із попереднього запуску, тому Pod-и Django у стані `ImagePullBackOff` доти, доки в Jenkins не пройде перша збірка (**Build Now**). Це очікувана поведінка, а не помилка: після збірки Jenkins пушить образ, змінює тег у репозиторії чарту, і Argo CD сам розгортає застосунок.

Тег образу має вигляд `v1.0.<номер збірки>-<короткий SHA коміту>`. SHA потрібен, бо репозиторій ECR має `IMMUTABLE`-теги: після перевстановлення Jenkins нумерація починається з 1, і без SHA пуш `v1.0.1` упав би.

## Чарт: копія в репозиторії і джерело правди

Чарт Django існує у двох місцях: `charts/django-app/` у цьому репозиторії і `charts/django-app/` у репозиторії `Stenvar21/goit-django-chart`. **Джерело правди це `goit-django-chart`**: саме його читає Argo CD і в нього пише Jenkins. Копія тут (з тегом `v1` у `values.yaml`) подана як приклад структури для перевірки, і тому її тег закономірно відрізняється від актуального в репозиторії чарту.

## Токен GitHub

GitHub fine-grained token: Contents read and write on the chart repo goit-django-chart, read on the app repo goit-my-microservice-project. Pass via TF_VAR_github_token, never commit

Jenkins пушить тег у `goit-django-chart`, а Argo CD читає з нього. Права на читання `goit-my-microservice-project` потрібні, бо Jenkins клонує звідти `Jenkinsfile`, якщо репозиторій приватний. Токен передається лише змінною середовища `TF_VAR_github_token` і потрапляє тільки в Kubernetes Secret, JCasC Jenkins і `set_sensitive` Argo CD.

## Безкоштовний план AWS

Акаунт, на якому перевірявся модуль, працює на безкоштовному плані AWS. Це дало такі обмеження:

- RDS: AWS відхилив період бекапів 7 днів (`FreeTierRestrictionError`). За документацією AWS безкоштовний план охоплює для RDS лише `db.t3.micro` і `db.t4g.micro`. Тому в кореневому `main.tf` для звичайної RDS задано `db.t3.micro` і `backup_retention_period = 1`; з цими значеннями база створилась. Окремо клас `db.t3.medium` на цьому акаунті ми не пробували.
- Aurora: provisioned-кластер відхиляється вимогою `WithExpressConfiguration`. Зняти обмеження можна переходом на платний план.

На звичайному платному акаунті можна ставити `db.t3.medium` і `backup_retention_period = 7` без змін у модулі.

## Як видалити створене

Платні ресурси (NAT-шлюз, база) треба видаляти одразу після перевірки. Лише база й мережа:

```bash
terraform destroy -target=module.rds -target=module.vpc
mv backend.tf backend.tf.off                              # стейт назад у локальний файл
terraform init -migrate-state -force-copy
terraform destroy -target=module.s3_backend               # бакет і таблиця DynamoDB
mv backend.tf.off backend.tf
```

Якщо піднімався повний проєкт, спочатку видаліть Kubernetes-ресурси, що створюють балансувальники (`kubectl -n argocd delete application django-app`, `helm uninstall metrics-server -n kube-system`), дочекайтесь, поки балансувальники зникнуть (`aws elb describe-load-balancers --region us-west-2`), далі `terraform destroy -target=module.jenkins -target=module.argo_cd`, потім `terraform destroy -target=module.eks -target=module.ecr -target=module.vpc -target=module.rds`, і наприкінці ті самі чотири рядки зі стейтом і бакетом.

Перевірка, що акаунт порожній: `aws rds describe-db-instances`, `aws rds describe-db-clusters`, `aws ec2 describe-nat-gateways --filter Name=state,Values=pending,available`, `aws ec2 describe-addresses`.

## Відмінності від лекції

- **Пароль** не лежить у коді: змінна `sensitive` і `TF_VAR_db_password` (у лекції `admin123AWS23` прямо в `main.tf`).
- **Security Group** пускає лише CIDR VPC (або `allowed_cidr_blocks`), а не `0.0.0.0/0`, і порт залежить від двигуна, а не жорстко 5432.
- **`publicly_accessible = false`** за замовчуванням (у лекції `true`).
- **`backup_retention_period`** має тип `number` (у лекції `string` із порожнім дефолтом).
- **Aurora:** параметри `max_connections`, `log_statement` і `work_mem` доступні (`IsModifiable = True`) у параметр-групі **інстансів** Aurora PostgreSQL (перевірено `describe-engine-default-parameters`, сімейство `aurora-postgresql17`; `max_connections` статичний, решта динамічні). Тому модуль застосовує змінну `parameters` до `aws_db_parameter_group.aurora`, а кластерну групу лишає для `cluster_parameters`.
- **Змінна `aurora_instance_count`** з лекції ніде не використовувалась, тому лишено одну `aurora_replica_count`.
- **`skip_final_snapshot`** керується змінною (`true` для навчання), щоб `destroy` не лишав платних snapshots і не падав на повторі з тим самим іменем.
- **Шифрування** сховища ввімкнено (`storage_encrypted = true`).
- **Версії** `17.2` (RDS) і `15.3` (Aurora) із лекції не актуальні. У проєкті використано `17.12`: її наявність для обох двигунів у регіоні підтверджено `describe-db-engine-versions` і `describe-orderable-db-instance-options`.
- Лекція згадує **RDS Proxy** і read-replica для звичайної RDS, але в її коді їх немає. Тут їх теж не реалізовано (поза ТЗ), а читачі доступні в Aurora через `aurora_replica_count`.

## Зауваження ментора до ДЗ 8-9

| Зауваження | Як враховано |
|---|---|
| Додати короткий SHA коміту до тегу | `Jenkinsfile`: тег `v1.0.<N>-<sha>` (перевірено читанням коду; живий запуск Jenkins у цьому ДЗ не виконувався) |
| README: після чистого `apply` ECR порожній | Розділ «Повний проєкт», абзац про `ImagePullBackOff` |
| Чарт у двох місцях | Розділ «Чарт»: джерело правди `goit-django-chart`, копія позначена як приклад |
| Опис `github_token` і README суперечать | Один текст у `variables.tf` і README (README генерується скриптом з `variables.tf`, див. нижче) |
| `SECRET_KEY` і `DEBUG` зі змінних | `settings.py` читає `DJANGO_SECRET_KEY` і `DJANGO_DEBUG`; без ключа і при `DEBUG=false` застосунок не стартує. У демонстраційному чарті `DJANGO_DEBUG: "true"`, для реального використання вимкніть його і задайте ключ через Secret |

Свідомо **не змінювалось** (необов'язкові рекомендації, поза ТЗ цього ДЗ і без повного запуску EKS не перевіряються): пароль-заглушка `change_me` у `values.yaml` (External Secrets), PVC для Postgres (вбудований Postgres у чарті призначений для навчання, у реальному середовищі його замінює RDS), `metrics-server` через `helm_release`, фіксація версій образів Kaniko і `alpine/git`.

## Як узгоджено документацію з кодом

Таблиці змінних, виходів і приклад `module "rds"` вище згенеровано скриптом безпосередньо з `modules/rds/variables.tf`, `modules/rds/outputs.tf` і `main.tf`, а не переписано вручну, тому вони не розходяться з кодом.
