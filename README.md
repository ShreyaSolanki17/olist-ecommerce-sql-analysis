# Olist E-Commerce SQL Analysis

A PostgreSQL analysis of the Brazilian E-Commerce Public Dataset by Olist, covering
revenue, customer behavior, delivery performance, product categories, reviews,
and seller performance.

## Business Question

Which products and regions drive revenue, how satisfied are customers, how well
does delivery perform, and how many customers return?

## Key Findings

- Delivered orders generated **13,221,498.11** in product-price revenue across
  **96,478** orders, with an average order value of **137.04**.
- The top product category was **health and beauty**, with
  **1,233,131.72** in revenue.
- Only **3.00%** of customers with delivered orders made repeat delivered
  purchases.
- Late deliveries had an average review score of **2.57**, compared with
  **4.29** for on-time deliveries.
- São Paulo led both customer-state and seller-state revenue:
  **5,067,633.16** from customers and **8,509,511.46** from sellers.

## Dataset

The project uses the [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce).
It contains roughly 100,000 orders from 2016–2018 across nine related CSV
datasets.

The geolocation CSV is not loaded because its ZIP prefixes are not unique and
therefore cannot be used directly as a primary or foreign key.

Download instructions are in [data/README.md](data/README.md). Raw CSV files
remain in `data/raw/` and are excluded from Git.

## Tools

- PostgreSQL 15
- `psql`
- SQL CTEs
- Window functions
- Database views and indexes
- dbdiagram.io for the ER diagram

## Database Schema

![Entity Relationship Diagram](images/er_diagram.png)

The database contains customers, orders, order items, payments, reviews,
products, sellers, and product-category translations. Parent-child foreign-key
relationships are defined in [`sql/01_schema.sql`](sql/01_schema.sql).

## Project Structure

```text
olist-ecommerce-sql-analysis/
├── README.md
├── .gitignore
├── data/
│   ├── raw/
│   └── README.md
├── sql/
│   ├── 01_schema.sql
│   ├── 02_load_data.sql
│   ├── 03_data_quality_checks.sql
│   ├── 04_revenue_analysis.sql
│   ├── 05_customer_analysis.sql
│   ├── 06_delivery_analysis.sql
│   ├── 07_reviews_analysis.sql
│   ├── 08_advanced_analysis.sql
│   └── 09_views_and_indexes.sql
├── images/
│   └── er_diagram.png
└── results/
```

## Reproduce the Analysis

1. Install PostgreSQL and start the server.
2. Create the project database:

   ```bash
   createdb olist_analysis
   ```

3. Create the tables:

   ```bash
   psql -d olist_analysis -f sql/01_schema.sql
   ```

4. Download the Olist CSV files and place them in `data/raw/archive/`.
5. Load the data:

   ```bash
   psql -d olist_analysis -f sql/02_load_data.sql
   ```

6. Run each analysis script as needed:

   ```bash
   psql -P pager=off -d olist_analysis -f sql/03_data_quality_checks.sql
   psql -P pager=off -d olist_analysis -f sql/04_revenue_analysis.sql
   psql -P pager=off -d olist_analysis -f sql/05_customer_analysis.sql
   psql -P pager=off -d olist_analysis -f sql/06_delivery_analysis.sql
   psql -P pager=off -d olist_analysis -f sql/07_reviews_analysis.sql
   psql -P pager=off -d olist_analysis -f sql/08_advanced_analysis.sql
   psql -P pager=off -d olist_analysis -f sql/09_views_and_indexes.sql
   ```

## Analysis Notes

- Revenue uses item prices and excludes freight unless a metric explicitly says
  otherwise.
- Customer purchase frequency uses `customer_unique_id`, not
  `customer_id`, to identify a person across orders.
- Revenue and customer analyses use delivered orders.
- Source NULLs and invalid lifecycle timestamps remain visible in the database;
  metric-specific filters exclude rows or timestamps that cannot support the
  calculation.

## Repository

https://github.com/ShreyaSolanki17/olist-ecommerce-sql-analysis
