# Cross-Asset Momentum & Risk Analytics

**SQL-driven quantitative research and portfolio backtesting**  
Paulina Lange | Python · DuckDB · SQL · pandas · Matplotlib

## Executive summary

Can a monthly cross-asset momentum strategy outperform a passive S&P 500 benchmark on a risk-adjusted basis after transaction costs?

Using 13,830 daily price observations for five ETFs (2015–2025), this project constructs a six-month relative momentum signal in SQL, selects the two highest-ranked assets each month, and backtests the resulting long-only portfolio against SPY buy-and-hold and a monthly rebalanced equal-weight portfolio.

**Result:** the tested momentum strategy does not outperform either benchmark in cumulative return, Sharpe ratio or full-period Calmar ratio. SPY delivers the highest terminal wealth; equal weight delivers the highest risk-adjusted performance. Trading costs reduce momentum terminal wealth by approximately 6.04%, but do not fully explain its underperformance.

![Net equity curves for momentum, SPY and equal weight](results/strategy_equity_curve.png)

## Backtest results

All portfolios start with USD 10,000 on 2015-08-03 and are evaluated through 2025-12-31. Results include modelled trading costs; risk metrics use daily portfolio valuations.

| Metric | Momentum | SPY buy & hold | Equal weight |
|---|---:|---:|---:|
| Terminal wealth (USD) | 26,480.34 | **38,742.15** | 30,899.42 |
| Total return | 164.80% | **287.42%** | 208.99% |
| CAGR | 9.80% | **13.89%** | 11.44% |
| Annualized volatility | 15.45% | 18.06% | **12.44%** |
| Maximum drawdown | −31.90% | −33.72% | **−25.93%** |
| Sharpe ratio (risk-free rate = 0) | 0.6838 | 0.8122 | **0.9348** |
| Full-period Calmar ratio | 0.3074 | 0.4120 | **0.4413** |

### Risk and trading costs

![Daily drawdowns of momentum, SPY and equal weight](results/strategy_drawdowns.png)

- Momentum beats SPY in 62 of 125 holding periods (49.60%) and equal weight in 69 (55.20%), but compounds to lower wealth than both. Winning more often does not guarantee a better terminal outcome.
- The average excess holding-period return versus SPY is −0.3357 percentage points.
- Average traded notional (buy plus sell) is 49.80% of pre-trade capital per period; the maximum is 200%.
- Momentum terminal wealth is USD 28,182.07 before costs and USD 26,480.34 after costs. The USD 1,701.73 difference includes the impact on compounding, not just fees paid.
- Equal weight has both a higher CAGR and lower volatility than momentum in this sample.

[Full performance scorecard](results/performance_scorecard.csv) · [Cost analysis](results/cost_summary.csv) · [Benchmark outperformance](results/outperformance_summary.csv)

## Data and relational model

Source: Yahoo Finance, accessed through the [yfinance](https://github.com/ranaroussi/yfinance) Python library. Historical prices are downloaded with `auto_adjust=False`; analysis uses the adjusted close as a total-return proxy. All results are in USD.

| Ticker | Exposure | Asset class |
|---|---|---|
| SPY | S&P 500 | Equity |
| QQQ | Nasdaq-100 | Equity |
| IWM | US small-cap equities | Equity |
| TLT | Long-term US Treasury bonds | Fixed income |
| GLD | Gold | Commodity |

- Price sample: 2015-01-02 to 2025-12-31; 2,766 sessions per ETF.
- Data quality checks: duplicate ticker/date pairs, missing or invalid values in tested fields and cross-asset calendar consistency.
- First valid momentum signal: 2015-07-31; 126 monthly signals, of which 125 can be executed within the data sample. The final signal is not traded.

The DuckDB database uses a daily price table and a separate asset metadata table. The relationship is logical one-to-many (the prices table does not enforce a foreign key).

```mermaid
erDiagram
    assets ||--o{ prices : ticker
    assets {
        VARCHAR ticker PK
        VARCHAR asset_name
        VARCHAR asset_class
        VARCHAR exposure
    }
    prices {
        VARCHAR ticker
        DATE trade_date
        DOUBLE adj_close
        DOUBLE open
        DOUBLE high
        DOUBLE low
        DOUBLE close
        BIGINT volume
    }
```

The observation key for prices is the combination of ticker and trade_date, checked through SQL.

## Research methodology

1. Download prices using Python and load them into DuckDB.
2. Perform quality checks and calculate daily and monthly returns, normalized performance, rolling volatility, drawdowns and correlations in SQL.
3. At each month-end, compute trailing six-month momentum: adjusted month-end price divided by the price six months earlier, minus one.
4. Rank assets by momentum, with alphabetical ticker order as deterministic tie-breaker. Assign 50% target weight to each of the top two; the remaining weights are zero.
5. Execute at the close of the next available trading session, not the signal-day close. Hold positions until the next execution date, with weights drifting as prices change. Final positions are marked to market, not liquidated.
6. Apply a proportional fee of 10 basis points to the sum of absolute changes between pre-trade drifted weights and new target weights; include the initial purchase. Equal weight is reset to 20% per ETF on the same dates; SPY only incurs the initial purchase cost.
7. Compound net holding-period returns and reconstruct daily equity. Compare portfolio performance over the same dates and verify daily equity matches the holding-period curve at all period ends.

Volatility is annualized with 252 trading sessions; Sharpe is computed using the arithmetic mean of daily returns and a zero risk-free rate. CAGR uses actual elapsed calendar time (days / 365.25). Maximum drawdown is measured against the running peak of daily equity; the full-period Calmar ratio is CAGR divided by the absolute maximum drawdown.

![Monthly target weights by ETF](results/momentum_allocation.png)

The allocation chart represents signal-month target weights, not daily realized holdings. QQQ was selected in 80 of 126 signals (63.49%). Average target allocation was 70.24% equities, 19.44% gold and 10.32% fixed income.

### Market analysis

![Pearson correlation matrix of daily ETF returns](results/correlation_matrix.png)

Daily return correlations show strong positive dependence among equity ETFs (QQQ–SPY: 0.934). Gold has near-zero correlations with equities (0.044–0.052); TLT is weakly negatively correlated with equities (−0.185 to −0.131). These sample-dependent relationships help explain why a diversified equal-weight benchmark is informative.

Additional figures: [historical performance](results/historical_performance.png), [rolling volatility](results/rolling_volatility.png), [asset drawdowns](results/asset_drawdowns.png), [monthly winners](results/monthly_winners.png). See the [asset scorecard](results/asset_scorecard.csv) for full ETF-level metrics.

## SQL implementation highlights

SQL is the analytical engine; Python handles ingestion, plotting and exports.

| SQL technique | Application |
|---|---|
| CTEs | Multi-step return, signal and risk calculations |
| INNER JOIN, SELF JOIN, CROSS JOIN | Price/metadata relationships, aligned correlations and benchmark comparisons |
| LAG, LEAD, FIRST_VALUE | Returns, historical momentum, execution periods and indexed prices |
| ROW_NUMBER, DENSE_RANK, RANK | Month-end selection, momentum ranking and performance rankings |
| Window frames, STDDEV_SAMP, MAX | Rolling volatility and historical running peaks |
| SUM, LN, EXP over windows | Compounded portfolio equity |
| FILTER, CORR, ARG_MIN, ARG_MAX | Conditional metrics, correlation and endpoint values |

Example: ranking the six-month momentum signal using only available month-end observations:

```sql
WITH historical_prices AS (
    SELECT ticker, month, month_end_date, month_end_price,
           LAG(month_end_price, 6) OVER (
               PARTITION BY ticker ORDER BY month
           ) AS price_6m_ago
    FROM monthly_returns
),
signals AS (
    SELECT ticker, month, month_end_date,
           month_end_price / price_6m_ago - 1 AS momentum_6m
    FROM historical_prices
    WHERE price_6m_ago IS NOT NULL
)
SELECT *,
       ROW_NUMBER() OVER (
           PARTITION BY month
           ORDER BY momentum_6m DESC, ticker ASC
       ) AS momentum_rank
FROM signals;
```

The [notebook](cross_asset_momentum.ipynb) contains the entire pipeline and saved research outputs. The [SQL examples](sql/) contain selected queries from the notebook for quick review; they depend on upstream views defined in the notebook and are not a separate execution pipeline.

## Reproduce the analysis

### Locally

From the repository root, in a Python environment:

```bash
python -m pip install -r requirements.txt
python -m jupyter notebook
```

Open [cross_asset_momentum.ipynb](cross_asset_momentum.ipynb) and select **Run All**. Internet access is required for downloading data. The notebook creates `data/` and `results/` automatically. Run from the repository root; the notebook also recognizes Kaggle's working directory.

### Kaggle

Upload the notebook, enable internet access, install missing dependencies (e.g. `%pip install duckdb yfinance`), then run all cells. Results are saved under `/kaggle/working/results/`.

The supplied Kaggle run completed on 2026-12-21 (Python 3.13.18) with all 68 code cells and no recorded cell errors. This repository includes those research results and a lightly adapted notebook for local use. Exact dependency versions were not recorded in the source notebook; the requirements are intentionally unpinned. Data-provider revisions and package versions may cause small differences when rerunning. The adapted notebook has not been independently executed end-to-end in a fresh environment.

Raw downloaded prices and the local DuckDB database are excluded from the repository; the included CSVs contain aggregated research results.

## Repository structure

```text
cross-asset-momentum-sql/
├── README.md
├── cross_asset_momentum.ipynb
├── requirements.txt
├── .gitignore
├── sql/                         # Selected SQL examples
└── results/                     # Eight figures and six CSV summaries
```

## Limitations and future work

- Five retrospectively selected ETFs and a single historical sample create potential selection bias and limit generalizability.
- No independent out-of-sample, walk-forward validation, parameter sensitivity study or formal statistical inference has been performed.
- Adjusted closing prices approximate total-return growth; simulated next-session closing execution is not an exact fill or explicit dividend cash-flow model.
- Proportional costs approximate traded notional before charging fees; taxes, bid-ask spreads, slippage and market impact are not separately modelled.
- The daily equity convention records the rebalance-date value before new trades, reflecting their costs at the next daily observation. Intraday drawdowns are not captured.
- Sharpe ratios assume a zero risk-free rate and conventional square-root-of-time annualization.
- Calendar checks detect discrepancies between assets, not sessions missing for all assets simultaneously.

Potential extensions include alternate momentum horizons, volatility-adjusted portfolio weights, sensitivity analysis, a time-varying risk-free rate and walk-forward testing. These are not part of the current experiment.

This is an educational historical research project, not investment advice or evidence of future strategy performance.
