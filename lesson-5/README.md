# Terraform: S3 backend, VPC, ECR (lesson-5)

Інфраструктура в AWS (регіон `us-west-2`), описана як код за допомогою Terraform.
Проєкт складається з трьох модулів: бекенд для стейтів, мережа (VPC) і репозиторій Docker-образів (ECR).

## Структура проєкту

```
lesson-5/
├── main.tf              # провайдер AWS і виклик модулів
├── backend.tf           # бекенд для стейтів (S3 + DynamoDB)
├── outputs.tf           # загальні вихідні дані
├── .gitignore           # файли, які не потрапляють у Git (стейт, .terraform/)
├── .terraform.lock.hcl  # зафіксовані версії провайдерів
├── modules/
│   ├── s3-backend/      # S3-бакет і таблиця DynamoDB
│   ├── vpc/             # VPC, підмережі, Internet Gateway, NAT Gateway, маршрути
│   └── ecr/             # репозиторій ECR
└── README.md
```

## Вимоги

- Terraform 1.5 або новіший
- AWS CLI з налаштованими обліковими даними (`aws sts get-caller-identity` має працювати)
- Права на створення S3, DynamoDB, VPC/EC2 та ECR

## Команди

```bash
terraform init      # завантажує провайдер і підключає модулі та бекенд
terraform plan      # показує, що буде створено або змінено
terraform apply     # створює ресурси (потрібне підтвердження yes)
terraform destroy   # видаляє всі ресурси
```

## Модулі

### s3-backend

Створює сховище для Terraform state:
- S3-бакет зі ввімкненим версіюванням і закритим публічним доступом;
- таблицю DynamoDB `terraform-locks` для блокування стейту, щоб одночасні запуски не зіпсували його.

Вхідні змінні: `bucket_name`, `table_name`.
Виходи: `s3_bucket_name`, `s3_bucket_url`, `dynamodb_table_name`.

### vpc

Створює мережу:
- VPC з CIDR `10.0.0.0/16`;
- 3 публічні й 3 приватні підмережі в зонах `us-west-2a/b/c`;
- Internet Gateway і публічну таблицю маршрутів;
- NAT Gateway (з Elastic IP) і приватну таблицю маршрутів.

Вхідні змінні: `vpc_cidr_block`, `public_subnets`, `private_subnets`, `availability_zones`, `vpc_name`.
Виходи: `vpc_id`, `public_subnets`, `private_subnets`, `internet_gateway_id`, `nat_gateway_id`.

### ecr

Створює репозиторій для Docker-образів:
- автоматичне сканування образів після push;
- незмінні теги (`IMMUTABLE`);
- політику доступу до репозиторію.

Вхідні змінні: `ecr_name`, `scan_on_push`.
Виходи: `repository_url`, `repository_arn`.

## Важливі зауваження

- Ім'я S3-бакета (`bucket_name` у `main.tf` і `bucket` у `backend.tf`) має бути унікальним у всьому AWS.
- **NAT Gateway платний** (приблизно 0,045 USD за годину). Після перевірки видаляйте мережу: `terraform destroy -target=module.vpc`.
- VPC (разом із NAT Gateway) було створено й перевірено, а потім видалено, щоб не платити за NAT Gateway. Для повторного створення достатньо `terraform apply`.

## Перший запуск і відновлення після destroy

Бакет для стейту створюється самим цим проєктом, тому порядок такий:

1. Закоментувати вміст `backend.tf`.
2. `terraform init` і `terraform apply`: створюються S3 і DynamoDB.
3. Розкоментувати `backend.tf`.
4. `terraform init -migrate-state`: стейт переноситься в S3 (при першому запуску). Після повного `terraform destroy` замість цього використовується `terraform init -reconfigure`.
