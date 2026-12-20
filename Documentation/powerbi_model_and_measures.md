# Power BI model, measures and page spec

The relationships, measures and the `Delay Bucket` column below were checked against the finished `Dashboard.pbix`, so they match the file. Expected values come from the Python and SQL results. Those for measures shown on the dashboard were confirmed in Power BI; the rest (Freight, Items Sold, Avg Delivery Days, Revenue MoM %, Category Share %) were not displayed anywhere, so they are unchecked in Power BI.

## Data model (star schema)

Source: the six tables in `Cleaned/`, loaded into MySQL and imported into Power BI (Import mode).

| One side (dimension) | Many side (fact) | Cardinality | Filter direction | Active |
|---|---|---|---|---|
| dim_products[product_id] | fact_order_items[product_id] | one to many | single | yes |
| dim_sellers[seller_id] | fact_order_items[seller_id] | one to many | single | yes |
| fact_orders[order_id] | fact_order_items[order_id] | one to many | single | yes |
| dim_date[date] | fact_orders[purchase_date] | one to many | single | yes |
| dim_customers[customer_id] | fact_orders[customer_id] | one to many | single | yes |

Why `dim_date` and `dim_customers` connect only to `fact_orders`: `fact_order_items` also carries `purchase_date` and `customer_id`, but linking those too would create a second filter path and Power BI would deactivate one. Filters reach the items through `fact_orders`.

Calculated column on `fact_orders`:

```DAX
Delay Bucket =
SWITCH (
    TRUE (),
    fact_orders[is_delivered] = 0 || ISBLANK ( fact_orders[delay_days] ), "Not delivered",
    fact_orders[delay_days] <= -1, "1 Early",
    fact_orders[delay_days] = 0, "2 On estimate day",
    fact_orders[delay_days] <= 3, "3 1-3 days late",
    fact_orders[delay_days] <= 7, "4 4-7 days late",
    "5 8+ days late"
)
```

## Rules that keep the numbers right

1. **Revenue** = item `price` on valid orders (not canceled or unavailable), from `fact_order_items`. Never a plain SUM of `order_revenue` or `total_payment`.
2. Count orders with a distinct count, not rows of the items table.
3. Count people with `customer_unique_id`; `customer_id` is generated per order.
4. Trend visuals use `dim_date[in_analysis_window] = 1` (Jan 2017 to Aug 2018); other months are partial or empty.

## Measures

### Sales

```DAX
Revenue = CALCULATE ( SUM ( fact_order_items[price] ), fact_order_items[is_valid_order] = 1 )
```
Expected: **13,494,400.74**

```DAX
Freight = CALCULATE ( SUM ( fact_order_items[freight_value] ), fact_order_items[is_valid_order] = 1 )
```
Expected: **2,241,126.29**

```DAX
Orders = CALCULATE ( DISTINCTCOUNT ( fact_order_items[order_id] ), fact_order_items[is_valid_order] = 1 )
```
Expected: **98,199**

```DAX
Items Sold = CALCULATE ( COUNTROWS ( fact_order_items ), fact_order_items[is_valid_order] = 1 )
```
Expected: **112,101**

```DAX
Avg Order Value = DIVIDE ( [Revenue], [Orders] )
```
Expected: **137.42**

```DAX
Freight % of Revenue = DIVIDE ( [Freight], [Revenue] )
```
Expected: **16.6%**

### Trend and share

```DAX
Revenue PM = CALCULATE ( [Revenue], DATEADD ( dim_date[date], -1, MONTH ) )
```

```DAX
Revenue MoM % = DIVIDE ( [Revenue] - [Revenue PM], [Revenue PM] )
```

```DAX
Revenue Share % = DIVIDE ( [Revenue], CALCULATE ( [Revenue], ALLSELECTED () ) )
```
Share of the visible total. In a Top N chart it is measured against the top N only, so it is used for state shares, not for the category chart.

```DAX
Category Share % = DIVIDE ( [Revenue], CALCULATE ( [Revenue], ALL ( dim_products ) ) )
```
Share of all revenue (removes the product filter), used for category tooltips.

### Delivery

```DAX
All Orders = DISTINCTCOUNT ( fact_orders[order_id] )
```
Expected: **99,441**

```DAX
Delivered Orders (with date) =
CALCULATE (
    COUNTROWS ( fact_orders ),
    fact_orders[is_delivered] = 1,
    NOT ISBLANK ( fact_orders[delivery_days] )
)
```
Expected: **96,470**

```DAX
Late Orders = CALCULATE ( COUNTROWS ( fact_orders ), fact_orders[is_late] = 1, fact_orders[is_delivered] = 1 )
```
Expected: **6,534**

```DAX
Late % = DIVIDE ( [Late Orders], [Delivered Orders (with date)] )
```
Expected: **6.77%**

```DAX
Median Delivery Days = CALCULATE ( MEDIAN ( fact_orders[delivery_days] ), fact_orders[is_delivered] = 1 )
```
Expected: **10** Median, not average: the slowest order took 209 days.

```DAX
Avg Delivery Days = CALCULATE ( AVERAGE ( fact_orders[delivery_days] ), fact_orders[is_delivered] = 1 )
```
Expected: **12.1**

### Satisfaction

```DAX
Avg Review Score = AVERAGE ( fact_orders[review_score] )
```
Expected: **4.09**

```DAX
Avg Score (Late) = CALCULATE ( AVERAGE ( fact_orders[review_score] ), fact_orders[is_late] = 1, fact_orders[is_delivered] = 1 )
```
Expected: **2.27**

```DAX
Avg Score (On Time) = CALCULATE ( AVERAGE ( fact_orders[review_score] ), fact_orders[is_late] = 0, fact_orders[is_delivered] = 1 )
```
Expected: **4.29**

### Customers

```DAX
Customers = CALCULATE ( DISTINCTCOUNT ( fact_orders[customer_unique_id] ), fact_orders[is_valid_order] = 1 )
```
Expected: **94,990**

```DAX
Repeat Customers = CALCULATE ( DISTINCTCOUNT ( fact_orders[customer_unique_id] ), fact_orders[customer_order_number] >= 2 )
```
Expected: **2,888**

```DAX
Repeat Rate = DIVIDE ( [Repeat Customers], [Customers] )
```
Expected: **3.04%** Use only with no date slicer: a second order can fall in a different month than the first.

### Sellers

```DAX
Top 10% Seller Revenue Share =
VAR SellerRev =
    ADDCOLUMNS (
        FILTER (
            ALL ( dim_sellers[seller_id] ),
            [Revenue] > 0
        ),
        "@rev", [Revenue]
    )
VAR N = COUNTROWS ( SellerRev )
VAR TopSellers =
    TOPN (
        INT ( N * 0.10 ),
        SellerRev,
        [@rev], DESC
    )
RETURN
    DIVIDE (
        SUMX ( TopSellers, [@rev] ),
        SUMX ( SellerRev, [@rev] )
    )
```
Expected: **67.4%**

```DAX
Seller Avg Score =
CALCULATE (
    [Avg Review Score],
    CROSSFILTER ( fact_orders[order_id], fact_order_items[order_id], BOTH )
)
```
`CROSSFILTER` lets the seller filter reach the orders table. Without it every seller would show the same global score.

```DAX
Seller Late % =
CALCULATE (
    [Late %],
    CROSSFILTER ( fact_orders[order_id], fact_order_items[order_id], BOTH )
)
```
Same `CROSSFILTER` pattern as Seller Avg Score.

### Card display helpers

```DAX
Orders (text) = FORMAT ( [Orders], "#,0" )
```
`FORMAT` output, used only on cards so the full number shows (98,199 instead of 98.2K). Cannot be used in charts.

```DAX
Customers (text) = FORMAT ( [Customers], "#,0" )
```

```DAX
Repeat Customers (Text) = FORMAT ( [Repeat Customers], "#,0" )
```

## Pages

| Page | Visuals |
|---|---|
| Overview | 6 KPI cards, revenue by month (line, window filter), top 10 states (bar), year and state slicers |
| Products & Sellers | top 10 categories, items sold vs revenue (scatter), top 15 seller scorecard, top-10%-of-sellers card |
| Delivery & Satisfaction | 4 cards, review score by delay bucket, late % by state, median delivery days by state (states with 500+ delivered orders) |
| Customers & Payments | 4 cards, orders by customer order number, payment type donut |

Screenshots: `Documentation/dashboard/`. Colors: navy #1A365D, blue #2B6CB0, orange #DD6B20 (one highlight), red #C53030 (bad only), teal #2A9D8F (good). Theme file: `PowerBI/olist_theme.json`.

## Known limits

- The `.pbix` is not in the repo (it holds a copy of the data and points at a local MySQL server). Rebuild it from `Cleaned/` or MySQL with this document.
- Only the measures shown on dashboard pages were compared with the Python and SQL results; there are no automated tests for Power BI.
