# Fleet Operations SQL Portfolio
### Operational Cost Reduction & Performance Analytics | SQL · Snowflake · Databricks

---

## What Problem Does This Solve?

A logistics fleet of 200 vehicles across 5 regions is suspected to be overspending on
reactive (unplanned) maintenance and carrying chronically underutilized assets. This
analysis uses SQL to quantify the cost exposure, identify the specific vehicles and
regions driving it, and produce actionable recommendations for the Fleet Operations,
Safety, and Finance teams.

---

## Business Impact

| Finding | Estimated Impact |
|---|---|
| Reactive maintenance = **82.9% of total maintenance spend** | Industry benchmark is <25%. Closing that gap represents ~$3.4M in recoverable annual spend |
| Central region fleet readiness at **67.6%** vs. 84.8% best-in-fleet | 10 unavailable vehicles × $1,200/day outsourced capacity cost = **$4.4M/year exposure** |
| 40+ vehicles spending **>40% above peer-type fuel average** | Targeted inspection program estimated to recover $180K–$320K annually |
| Top 10 maintenance vehicles consume **disproportionate OPEX** | Early retirement/replacement of flagged units could free $X in capital budget |
| Monthly KPI snapshot (June 2024): reactive maintenance at **46.2%** | Up from annual average — flags a seasonal maintenance surge requiring pre-positioning |

> *All dollar estimates modeled using industry benchmarks and dataset assumptions.
> Methodology documented in `/sql/fleet_analysis.sql` query headers.*

---

## What I Did

Designed and populated a normalized 5-table operational database (200 vehicles,
160 drivers, 30,000+ records spanning 2023–2024) reflecting real fleet management
system schemas. Wrote 14 SQL queries of escalating complexity covering fleet
readiness, maintenance cost analysis, fuel efficiency, dispatch performance, driver
scoring, total cost of ownership, and data quality validation.

**Skills demonstrated:** JOINs, CTEs, window functions (`RANK`, `LAG`, `AVG OVER`),
subqueries, CASE logic, aggregations, referential integrity checks, stored
procedure patterns, parameterized KPI snapshots — all translatable to
**Snowflake**, **Databricks SQL**, **SQL Server**, and **BigQuery**.

---

## Key Findings

- **Reactive maintenance is 82.9% of total spend** — a critical red flag. Industry
  best practice targets <25%. The top 20 most expensive vehicles account for a
  disproportionate share of reactive events, with Emergency Breakdown averaging
  $3,200/event vs. $180/event for preventive oil changes.

- **Central region has the lowest fleet readiness at 67.6%** — 17 points below the
  North region. Combined with its highest trip volume, this region carries the
  greatest operational risk.

- **Fuel cost anomaly detection (Q07)** identified 40+ vehicles spending 40%+ above
  their vehicle-type peer average — candidates for engine inspection, idle-time
  audit, or driver behavior review.

- **Driver performance scoring (Q09)** using composite safety + mission success
  metrics flags drivers for HIGH RISK, MONITOR, or GOOD STANDING tiers, providing
  safety teams a data-driven coaching prioritization list.

- **Rolling 3-month maintenance trend (Q14)** reveals seasonal cost spikes in Q3,
  enabling proactive budget positioning and preventive scheduling before the
  high-demand period.

- **Data quality validation (Q12)** confirms referential integrity across all
  five tables — zero orphaned records — mirroring pipeline validation checks
  built for production reporting environments.

---

## Recommendations

1. **Shift maintenance strategy to preventive-first.** Target <30% reactive spend
   within 12 months by implementing odometer-triggered service intervals for the
   top 20 high-cost vehicles identified in Q04.

2. **Reposition or retire Central region underutilized assets.** Six vehicles in
   Central logged fewer than 20 trips over two years. Redeployment to East/North
   reduces outsourced capacity spend without new acquisition.

3. **Flag 40+ fuel-anomalous vehicles for inspection** before the next Q3 seasonal
   peak. Expected recovery: $180K–$320K in excess fuel spend.

4. **Operationalize the monthly KPI snapshot (Q13)** as a scheduled Snowflake
   stored procedure feeding the executive Power BI dashboard — replacing manual
   monthly report builds.

5. **Implement driver tier review cadence.** HIGH RISK drivers (safety score <70
   AND mission success <85%) should enter a structured 30-day coaching program
   with re-evaluation before solo dispatch assignments.

---

## Technical Stack

| Layer | Tool |
|---|---|
| Query development | SQL (SQLite-compatible; translates to Snowflake / Databricks / SQL Server) |
| Data generation | Python (Pandas, NumPy) |
| Analytical patterns | CTEs, window functions, stored procedure patterns |
| BI layer (extension) | Power BI / Tableau / Looker (KPI snapshots feed directly) |
| Version control | Git / GitHub |

---

## Project Structure

```
fleet-operations-sql/
│
├── sql/
│   └── fleet_analysis.sql        # All 14 queries with inline business context
│
├── data/
│   ├── generate_data.py          # Reproducible data generation script
│   ├── fleet_operations.db       # SQLite database (run locally)
│   └── csv/
│       ├── vehicles.csv
│       ├── drivers.csv
│       ├── maintenance_logs.csv
│       ├── fuel_logs.csv
│       └── trips.csv
│
└── README.md
```

---

## How to Run

```bash
# Clone and navigate
git clone https://github.com/[your-username]/fleet-operations-sql
cd fleet-operations-sql

# Regenerate data (optional)
pip install pandas numpy
python data/generate_data.py

# Run queries — any SQLite client
sqlite3 data/fleet_operations.db < sql/fleet_analysis.sql

# Or open fleet_operations.db in DB Browser for SQLite / DBeaver
```

---

## Query Index

| # | Query | Skill Demonstrated | Business Output |
|---|---|---|---|
| Q01 | Fleet Readiness by Region | Aggregation, CASE | Readiness % per region |
| Q02 | Aging Fleet Risk | Conditional aggregation | % of fleet past replacement threshold |
| Q03 | Reactive vs Preventive Split | Window function (SUM OVER) | % of spend that is unplanned |
| Q04 | Top 20 Cost Vehicles | Multi-join, aggregation | Retirement candidate list |
| Q05 | Monthly Cost Trend | Date functions, GROUP BY | YoY maintenance budget view |
| Q06 | Fuel Cost by Region + Fuel Type | Multi-dimension aggregation | Regional fuel spend breakdown |
| Q07 | Fuel Anomaly Detection | CTE, peer benchmarking | Vehicles 40%+ above peer avg |
| Q08 | Mission Success by Region | Aggregation, KPI calc | Region-level ops performance |
| Q09 | Driver Performance Scorecard | CTE, RANK() OVER PARTITION | Driver risk tier classification |
| Q10 | Vehicle Utilization Tiers | LEFT JOIN, COALESCE, CASE | Underutilized asset identification |
| Q11 | Total Cost of Ownership | Multi-CTE, cost-per-mile | Retirement flag per vehicle |
| Q12 | Data Quality Validation | UNION ALL, NOT EXISTS | Referential integrity check |
| Q13 | Monthly KPI Snapshot | Multi-CTE, parameterized | Executive dashboard feed |
| Q14 | Rolling 3-Month Cost Trend | LAG(), AVG() OVER | Smoothed maintenance trajectory |

---

## Relevance to Fleet Operations Roles

This project directly mirrors analytical work performed in fleet-intensive environments:

- **Telemetry & service log extraction** → Q03, Q04, Q05, Q07
- **Fleet readiness & mission success KPIs** → Q01, Q08, Q13
- **Safety & driver performance metrics** → Q09
- **Data quality & pipeline validation** → Q12
- **Stored procedure / reporting pipeline patterns** → Q13
- **Snowflake / Databricks analytical layer design** → CTEs in Q07, Q09, Q11, Q13, Q14

---

*Built to reflect real-world fleet operations analytics work across logistics,
aviation ground ops, and large corporate fleet environments.*
