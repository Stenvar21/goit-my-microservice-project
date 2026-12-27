# RDS-модуль для Terraform: звичайна RDS або Aurora (lesson-db-module)

Модуль `modules/rds` створює **звичайну RDS-базу** або **Aurora-кластер** залежно від прапорця `use_aurora`. У будь-якому режимі він створює DB Subnet Group, Security Group і Parameter Group (`max_connections`, `log_statement`, `work_mem`). Регіон `us-west-2`.

Модуль вбудований у проєкт з ДЗ 8-9 (VPC, ECR, EKS, Jenkins, Argo CD): Django в EKS працює з цією базою, а пароль бази передається через Secret, створений Terraform, а не через Git.

## Структура модуля

```
modules/rds/
├── rds.tf        # звичайна RDS: aws_db_instance + parameter group
├── aurora.tf     # Aurora: cluster, writer, readers, parameter groups
├── shared.tf     # спільне: subnet group, security group
├── variables.tf  # змінні з типами, описами й дефолтами
└── outputs.tf
```

| Ресурс | `use_aurora = false` | `use_aurora = true` |
|---|---|---|
| `aws_db_subnet_group`, `aws_security_group` | так | так |
| `aws_db_parameter_group.standard` + `aws_db_instance` | так | ні |
| `aws_rds_cluster` + cluster parameter group | ні | так |
| `aws_db_parameter_group.aurora` (параметри інстансів) | ні | так |
| `aws_rds_cluster_instance`: writer + readers | ні | так (`aurora_replica_count`) |

## Приклад використання

```hcl
module "rds" {
  source = "./modules/rds"

  name       = "lesson-db-module-db"
  use_aurora = false            # true = Aurora-кластер

  engine                     = "postgres"
  engine_version             = "17.12"
  parameter_group_family_rds = "postgres17"

  instance_class     = "db.t3.micro"
  db_name            = "myapp"
  username           = "dbadmin"
  password           = var.db_password    # TF_VAR_db_password
  vpc_id             = module.vpc.vpc_id
  subnet_private_ids = module.vpc.private_subnets
  multi_az           = false

  parameters = {
    max_connections = "200"
    log_statement   = "ddl"
    work_mem        = "4096"
  }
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

## Як змінити тип БД, двигун, клас інстансу

- **RDS чи Aurora:** `use_aurora = true` (у корені `terraform apply -var use_aurora=true`). Terraform знищить один набір ресурсів і створить інший, дані не переносяться. Для Aurora задаються `engine_cluster`, `engine_version_cluster`, `parameter_group_family_aurora`.
- **Двигун:** `engine = "postgres"`, `"mysql"` або `"mariadb"` (Aurora: `"aurora-postgresql"` або `"aurora-mysql"`). Порт Security Group підбирається сам (3306 або 5432). Для MySQL задайте свою мапу `parameters`, бо `log_statement` і `work_mem` є лише в PostgreSQL.
- **Версія:** разом із сімейством параметр-групи, наприклад `"18.x"` і `postgres18`. Доступні версії: `aws rds describe-db-engine-versions --engine postgres --query 'DBEngineVersions[-8:].[EngineVersion,DBParameterGroupFamily]' --output table`.
- **Клас інстансу:** `instance_class`. Aurora PostgreSQL вимагає щонайменше `db.t3.medium`.
- **Решта:** `multi_az`, `aurora_replica_count`, `allocated_storage`, `publicly_accessible` (тоді обмежте `allowed_cidr_blocks`), для продакшену `skip_final_snapshot = false` і `deletion_protection = true`.

## Як запустити

Секрети передаються лише змінними середовища:

```bash
read -rs TF_VAR_db_password; export TF_VAR_db_password    # 8+ символів, без пробілів і / @ "
read -rs TF_VAR_github_token; export TF_VAR_github_token  # для Jenkins і Argo CD
```

Токен GitHub: GitHub fine-grained token: Contents read and write on the chart repo goit-django-chart, read on the app repo goit-my-microservice-project. Pass via TF_VAR_github_token, never commit

Перший запуск (бакет для стейту створює сам проєкт):

```bash
cd lesson-db-module
mv backend.tf backend.tf.off && terraform init
terraform apply -target=module.s3_backend          # бакет і таблиця
mv backend.tf.off backend.tf && terraform init -migrate-state
terraform apply                                    # 49 ресурсів, ~16 хвилин
# або лише мережа й база: terraform apply -target=module.vpc -target=module.rds
```

Після чистого `apply` ECR порожній, тому поди Django у `ImagePullBackOff` до першої збірки в Jenkins (**Build Now**). Тег образу `v1.0.<N>-<sha>`: SHA потрібен, бо теги в ECR `IMMUTABLE`.

## Як перевірити

```bash
aws rds describe-db-instances --db-instance-identifier lesson-db-module-db \
  --query 'DBInstances[0].{Status:DBInstanceStatus,Version:EngineVersion,Class:DBInstanceClass,Public:PubliclyAccessible}' --output table
aws eks update-kubeconfig --name lesson-db-module-eks
kubectl -n argocd get applications                       # django-app: Synced / Healthy
kubectl exec deploy/django-app-django -- python manage.py migrate   # міграції в RDS
kubectl get hpa                                          # cpu: N%/70%
```

![Jenkins](docs/jenkins-builds.png)

## Що перевірено

| Що | Результат |
|---|---|
| Звичайна RDS | Реальний `apply`: `postgres 17.12`, приватна, зашифрована, параметри застосовані |
| Повний проєкт | Реальний `apply`: Jenkins зібрав образи `v1.0.1-cec0d59` і `v1.0.2-cec0d59`, Argo CD `Synced/Healthy`, `migrate` пройшов у RDS, HPA бачить метрики. Потім `destroy`, акаунт порожній |
| Aurora | Лише `validate` і `plan` (27 ресурсів). Реальний `apply` відхилив безкоштовний план AWS, див. нижче |

## Обмеження безкоштовного плану AWS

- **RDS:** дозволено лише `db.t3.micro`/`db.t4g.micro`, бекапи 7 днів відхилено. Тому в `main.tf` задано `db.t3.micro` і `backup_retention_period = 1`.
- **Aurora:** помилка «To use Aurora clusters with free plan accounts you need to set WithExpressConfiguration». На безкоштовному плані доступні лише express-кластери зі стандартними налаштуваннями ([документація](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-free-tier.html)), без власної VPC і parameter group, а менших за `medium` класів Aurora не має. Тож Aurora-режим потребує платного плану; без змін коду він має працювати, але наживо **не перевірений**.

## Відмінності від лекції

- Пароль не в коді (`sensitive`, `TF_VAR_db_password`), Security Group пускає лише CIDR VPC, `publicly_accessible = false`, сховище зашифроване.
- Параметри Aurora застосовуються до параметр-групи **інстансів**: саме там `max_connections`, `log_statement`, `work_mem` доступні для зміни (перевірено `describe-engine-default-parameters`).
- Версії `17.2` і `15.3` з лекції не актуальні, використано `17.12`.

## Зауваження ментора до ДЗ 8-9

| Зауваження | Як враховано |
|---|---|
| SHA коміту в тегу | Тег `v1.0.<N>-<sha>`, перевірено наживо |
| ECR порожній після чистого `apply` | Абзац у «Як запустити» |
| Чарт у двох місцях | Джерело правди `goit-django-chart`, копія тут лише приклад |
| Опис токена не збігається з README | Текст у README узято з `variables.tf` |
| `SECRET_KEY` і `DEBUG` зі змінних | `DJANGO_SECRET_KEY`, `DJANGO_DEBUG` у `settings.py` |
| `change_me` у `values.yaml` | Пароль із Secret `django-app-db`, створеного Terraform |
| metrics-server через Terraform | Модуль `modules/metrics_server` (`helm_release`) |
| Версії образів | `alpine/git:v2.56.1`, Kaniko зафіксовано за digest (версійного debug-тегу немає) |

## Видалення

```bash
terraform destroy -target=module.jenkins -target=module.argo_cd -target=module.metrics_server -target=kubernetes_secret_v1.django_db
aws elb describe-load-balancers --query 'LoadBalancerDescriptions[].LoadBalancerName'   # дочекатися []
aws elbv2 describe-load-balancers --query 'LoadBalancers[].LoadBalancerName'            # дочекатися []
terraform destroy -target=module.eks -target=module.ecr -target=module.vpc -target=module.rds
mv backend.tf backend.tf.off && terraform init -migrate-state -force-copy
terraform destroy -target=module.s3_backend && mv backend.tf.off backend.tf
```
