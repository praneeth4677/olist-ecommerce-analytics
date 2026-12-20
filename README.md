# Olist E-Commerce Analytics

**SQL + Python + Power BI** analysis of ~100,000 orders from a Brazilian online marketplace (Olist, Sep 2016 to Oct 2018): raw CSVs, a cleaned star schema, MySQL analysis queries, written findings and a 4-page Power BI dashboard.

**Headline finding:** orders delivered late average a review score of **2.27 out of 5**, against **4.29** for on-time orders (and **1.70** when 8 or more days late).

## Dashboard

![Overview](Documentation/dashboard/01_overview.png)
![Products and sellers](Documentation/dashboard/02_products_sellers.png)
![Delivery and satisfaction](Documentation/dashboard/03_delivery_satisfaction.png)
![Customers and payments](Documentation/dashboard/04_customers_payments.png)

The `.pbix` file is not included (it holds a copy of the data and points at a local MySQL server). The model, every DAX measure and the page layout are documented in [`Documentation/powerbi_model_and_measures.md`](Documentation/powerbi_model_and_measures.md).

## Key findings

| # | Finding | Where |
|---|---|---|
| 1 | Revenue grew **138%** year over year (Jan-Aug 2018 vs 2017), then stayed flat at about R$0.84M-0.99M per month through 2018 | SQL Q2, Overview |
| 2 | The top 5 categories bring in about **40%** of revenue; **Sao Paulo alone is 38%** | SQL Q3, Q4 |
| 3 | **6.8%** of delivered orders arrive late; late orders score **2.27** vs **4.29** on time | SQL Q6, Delivery |
| 4 | Rio de Janeiro is late **12.1%** of the time, against 4.5% in Sao Paulo; the Northeast (MA 17.4%, CE 13.8%, BA 12.2%) is higher still | SQL Q5, Delivery |
| 5 | The top **10% of sellers earn 67.4%** of revenue (305 of 3,053 sellers) | SQL Q7, Products & Sellers |
| 6 | Only **3.0%** of customers (2,888 of 94,990) ever place a second order | SQL Q8, Customers |

Python and MySQL agree to the cent: valid-order revenue is **R$13,494,400.74** across 98,199 orders. The Power BI cards show the same totals (R$13.5M, 98,199 orders).

![Review score by delivery delay](Documentation/charts/03_score_by_delay.png)

## Questions answered
1. Is revenue growing? 2. What drives revenue (categories, states)? 3. How good is delivery, and does it affect satisfaction? 4. How dependent is the marketplace on a few sellers? 5. Do customers come back?

## Data decisions (and why)
- **Geolocation** has about 52 rows per zip prefix. Joined raw, it multiplies order rows and inflates revenue. It is collapsed to one row per zip prefix (mean latitude/longitude), and 42 out-of-Brazil coordinates are removed.
- **`review_id` is not a unique key** (814 duplicates; 547 orders have several reviews). The latest review per order is kept.
- **Payments have many rows per order** (2,961 orders). They are aggregated to one row per order before any join. Payments reconcile to items plus freight on 99.7% of orders.
- **Revenue = item `price`** on orders that are not canceled or unavailable. Freight is tracked separately and payments are used only for payment-method analysis.
- **`customer_id` is generated per order**, so people are counted with `customer_unique_id` (96,096 people vs 99,441 ids).
- **Analysis window Jan 2017 to Aug 2018.** Nov 2016 has no orders and Sep-Oct 2018 has 20, so partial months would look like a crash.
- Missing values are **flagged, not imputed** (for example 8 delivered orders with no delivery date, and 610 products with no category, labelled `unknown`). The 209-day maximum delivery time is kept, and delivery analysis uses medians.

## Repository structure
```
Python/
  01_data_cleaning.ipynb    audit, key checks, cleaning, star-schema export
  02_eda.ipynb              analysis and charts
SQL/
  mysql/       schema, load script, Python loader, 11 queries, test script   (tested on MySQL 8.0)
  sqlite/      same schema and queries, no server needed                    (tested)
  sqlserver/   T-SQL port                                                   (NOT run on a real server)
PowerBI/       theme file
Documentation/ dashboard screenshots, EDA charts, Power BI model and measures
Datasets/      put the raw Kaggle CSVs here (not in the repo)
Cleaned/       created by notebook 01 (not in the repo)
```

## How to reproduce
1. Download the 9 CSVs from the [Kaggle dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) into `Datasets/`.
2. `pip install -r requirements.txt`
3. Run `Python/01_data_cleaning.ipynb` top to bottom (writes the six tables to `Cleaned/`), then `02_eda.ipynb`.
4. SQL, MySQL 8.0+: run `SQL/mysql/01_schema.sql`, then load the data with either `02_load_data.sql` (needs `local_infile` enabled on client and server) or `python SQL/mysql/load_mysql.py`, then run `03_queries.sql`.
   In MySQL Workbench the relative path in `02_load_data.sql` may not resolve, so use the Python loader there (`pip install pymysql cryptography` first; it asks for your MySQL password).
   No server? `python SQL/sqlite/run_sql_tests.py` builds a SQLite database and runs every query.
5. Power BI: import the six tables and follow `Documentation/powerbi_model_and_measures.md`.

Expected row counts after loading: dim_date 791, dim_customers 99,441, dim_sellers 3,095, dim_products 32,951, fact_orders 99,441, fact_order_items 112,650.

### SQL test status
| Database | Status |
|---|---|
| SQLite 3.45 | Schema, load and all 11 queries run; results match the Python notebooks |
| MySQL 8.0 | Schema, load (strict mode) and all 11 queries run; all 11 results identical to SQLite. MySQL 5.7 is not supported (no window functions) |
| SQL Server 2017+ | **Not run on a real server.** Syntax-checked only; handled by hand: `TOP` vs `LIMIT`, integer `AVG`, no `GROUP BY 1`, text staging tables. Verify revenue 13,494,400.74, 305 sellers = 67.4% and 2,888 repeat customers after running |

## Limitations
- One marketplace sample; the findings describe this data, not e-commerce in general.
- Review score vs lateness is a **correlation**: late orders may also differ by distance, product or seller, so this does not prove lateness causes the low scores.
- The reorder rate by cohort (SQL Q11) is biased: earlier cohorts had more time to reorder.
- Revenue excludes freight and interest. Payments run about 0.02% above items plus freight, likely installment interest (not verified).
- Power BI is not covered by automated tests. The measures shown on the dashboard (revenue, orders, customers, late %, review scores, repeat rate, top-10% sellers) matched the Python and SQL results; measures not displayed on any page (for example Freight, Items Sold, Revenue MoM %, Category Share %) were not checked inside Power BI.

## Data source
Olist Brazilian E-Commerce Public Dataset on Kaggle (see the dataset page for its license). The raw data is not redistributed here.

## Author
Ananthuneni Naga Praneeth | https://www.linkedin.com/in/nagapraneeth24/ | https://github.com/praneeth4677
