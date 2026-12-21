-- Selected SQL from the notebook; requires upstream tables/views.

CREATE OR REPLACE VIEW drifted_weights AS

    SELECT
        h.entry_date,
        h.exit_date,
        h.ticker,
        h.target_weight,
        h.holding_return,

        h.target_weight * (1 + h.holding_return)
        / (1 + g.strategy_gross_return)
            AS end_weight

    FROM holding_returns AS h

    INNER JOIN gross_strategy_returns AS g
        ON h.entry_date = g.entry_date;

CREATE OR REPLACE VIEW portfolio_turnover AS

    WITH previous_weights AS (
        SELECT
            entry_date,
            ticker,
            target_weight,

            COALESCE(
                LAG(end_weight) OVER (
                    PARTITION BY ticker
                    ORDER BY entry_date
                ),
                0.0
            ) AS pre_trade_weight

        FROM drifted_weights
    )

    SELECT
        entry_date,

        SUM(
            ABS(target_weight - pre_trade_weight)
        ) AS traded_notional_ratio,

        SUM(
            ABS(target_weight - pre_trade_weight)
        ) * 0.001 AS transaction_cost

    FROM previous_weights

    GROUP BY entry_date;

CREATE OR REPLACE VIEW net_strategy_returns AS

    WITH equal_weight_drift AS (
        SELECT
            h.entry_date,
            h.ticker,

            0.2 * (1 + h.holding_return)
            / (1 + g.equal_weight_return)
                AS end_weight

        FROM holding_returns AS h

        INNER JOIN gross_strategy_returns AS g
            ON h.entry_date = g.entry_date
    ),

    equal_weight_previous AS (
        SELECT
            entry_date,
            ticker,

            COALESCE(
                LAG(end_weight) OVER (
                    PARTITION BY ticker
                    ORDER BY entry_date
                ),
                0.0
            ) AS previous_weight

        FROM equal_weight_drift
    ),

    equal_weight_costs AS (
        SELECT
            entry_date,

            SUM(ABS(0.2 - previous_weight)) * 0.001
                AS ew_cost

        FROM equal_weight_previous
        GROUP BY entry_date
    )

    SELECT
        g.entry_date,
        g.exit_date,
        g.strategy_gross_return,
        t.traded_notional_ratio,
        t.transaction_cost,

        (1 - t.transaction_cost)
        * (1 + g.strategy_gross_return) - 1
            AS strategy_net_return,

        CASE
            WHEN ROW_NUMBER() OVER (
                ORDER BY g.entry_date
            ) = 1

            THEN 0.999 * (1 + g.benchmark_return) - 1

            ELSE g.benchmark_return
        END AS spy_net_return,

        (1 - e.ew_cost)
        * (1 + g.equal_weight_return) - 1
            AS equal_weight_net_return

    FROM gross_strategy_returns AS g

    INNER JOIN portfolio_turnover AS t
        ON g.entry_date = t.entry_date

    INNER JOIN equal_weight_costs AS e
        ON g.entry_date = e.entry_date;

CREATE OR REPLACE VIEW equity_curves AS

    SELECT
        exit_date AS trade_date,

        10000 * EXP(
            SUM(LN(1 + strategy_net_return)) OVER w
        ) AS momentum_equity,

        10000 * EXP(
            SUM(LN(1 + spy_net_return)) OVER w
        ) AS spy_equity,

        10000 * EXP(
            SUM(LN(1 + equal_weight_net_return)) OVER w
        ) AS equal_weight_equity

    FROM net_strategy_returns

    WINDOW w AS (
        ORDER BY exit_date
        ROWS BETWEEN UNBOUNDED PRECEDING
            AND CURRENT ROW
    );
