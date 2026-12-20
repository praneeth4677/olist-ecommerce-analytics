# Olist E-Commerce Analytics (SQL + Python + Power BI)

End-to-end analysis of ~100k orders from the Olist Brazilian marketplace (Sep 2016 - Oct 2018):
raw CSVs -> cleaned star schema -> SQL analysis -> findings -> Power BI dashboard.

**Dataset:** [Olist Brazilian E-Commerce (Kaggle)](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce), 9 CSV files.

## Business questions
1. Is revenue growing? 2. What drives revenue (categories, states)? 3. How good is delivery, and does it affect satisfaction? 4. How dependent is the marketplace on a few sellers? 5. Do customers come back?

## Key findings (all reproducible from the notebooks / SQL)
| # | Finding | Evidence |
|---|---|---|
| 1 | Revenue grew **138%** YoY (Jan-Aug), but has **plateaued** at R$0.84-0.99M/month through 2018; Aug 2018 is 15% below the April peak | Q2, notebook 02 |
| 2 | Top 5 categories = **40%** of revenue; **São Paulo = 38%** of revenue (SP+RJ+MG = 63%) | Q3, Q4 |
| 3 | Late orders (6.8%) average a review score of **2.27 vs 4.29** on-time; 8+ days late = 1.70 | Q6 |
| 4 | **RJ** has a 12.1% late rate vs 4.5% in SP; the Northeast (MA, CE, BA) is 12-17% | Q5 |
| 5 | Top **10% of sellers = 67%** of revenue | Q7 |
| 6 | Only **3.0%** of customers ever place a second order | Q8 |

![Score by delay](Documentation/charts/03_score_by_delay.png)

## Key data decisions (and why)
- **Geolocation** has ~52 rows per zip prefix; joining it raw would multiply order rows and inflate revenue. Collapsed to one row per zip (mean lat/lng); 42 out-of-Brazil rows removed.
- **`review_id` is not a unique key** (814 duplicates; 547 orders have several reviews). Kept the latest review per order.
- **Payments are many-per-order** (2,961 orders). Aggregated to one row per order *before* joining. Payments reconcile to items + freight on 99.7% of orders.
- **Revenue = item `price`** for orders not canceled/unavailable; freight tracked separately; payments used only for payment-method analysis.
- **`customer_id` is per order**; customers are counted with `customer_unique_id` (96,096 people vs 99,441 ids).
- **Analysis window Jan 2017 - Aug 2018**: Nov 2016 has no orders and Sep/Oct 2018 have 20 orders in total, so partial months would look like crashes.
- Missing values are **flagged, not imputed** (e.g. 8 delivered orders with no delivery date; 610 products with no category -> `unknown`).
- The 209-day max delivery time is kept; delivery analysis uses medians/percentiles.

## Repository structure
```
Datasets/        raw Olist CSVs (not modified)
Python/
  01_data_cleaning.ipynb   audit, key checks, cleaning, star schema export
  02_eda.ipynb             analysis + charts
Cleaned/         star schema CSVs (fact_orders, fact_order_items, dim_*)
SQL/
  01_schema.sql            tables, keys, indexes
  02_queries.sql           11 business queries (window functions, CTEs)
  run_sql_tests.py         loads data, runs all queries, cross-checks vs Python
PowerBI/         dashboard (.pbix)
Documentation/
  PowerBI_Model_and_DAX.md model, measures, page spec, data dictionary
  charts/
```

## How to reproduce
1. Put the Kaggle CSVs in `Datasets/`.
2. `pip install pandas numpy matplotlib jupyter`
3. Run `Python/01_data_cleaning.ipynb`, then `02_eda.ipynb` (top to bottom).
4. `python SQL/run_sql_tests.py` builds a SQLite database, runs every query and checks the headline numbers match the notebooks.
5. Open Power BI and follow `Documentation/PowerBI_Model_and_DAX.md`.

**SQL dialect:** tested on SQLite 3.45 with standard SQL (CTEs, window functions). For MySQL 8 / PostgreSQL the schema and queries should run with at most type tweaks (not tested there).

## Limitations
- One marketplace sample; findings describe this data, not e-commerce generally.
- Review score vs lateness is a **correlation**; late orders may also differ by distance, product, or seller.
- Q11 (reorder rate by first-order month) is biased: earlier cohorts had more time to reorder, so falling rates in later cohorts are partly an artifact.
- Revenue excludes freight and interest; payments run ~0.02% above items + freight (likely installment interest, not verified).

## Tools
Python (pandas, matplotlib), SQL (window functions, CTEs), Power BI (star schema, DAX).
