-- Selected SQL from the notebook; requires upstream tables/views.

CREATE OR REPLACE VIEW execution_calendar AS

    WITH trading_dates AS (
        SELECT DISTINCT trade_date
        FROM prices
    ),

    signal_dates AS (
        SELECT DISTINCT signal_date
        FROM portfolio_weights
    )

    SELECT
        s.signal_date,

        MIN(t.trade_date) AS execution_date

    FROM signal_dates AS s

    INNER JOIN trading_dates AS t
        ON t.trade_date > s.signal_date

    GROUP BY s.signal_date;

CREATE OR REPLACE VIEW holding_periods AS

    WITH periods AS (
        SELECT
            signal_date,
            execution_date,

            LEAD(execution_date) OVER (
                ORDER BY execution_date
            ) AS next_execution_date

        FROM execution_calendar
    )

    SELECT
        signal_date,

        execution_date AS entry_date,

        COALESCE(
            next_execution_date,
            (SELECT MAX(trade_date) FROM prices)
        ) AS exit_date

    FROM periods;

CREATE OR REPLACE VIEW holding_returns AS

    SELECT
        w.signal_date,
        h.entry_date,
        h.exit_date,

        w.ticker,
        w.target_weight,

        p1.adj_close AS entry_price,
        p2.adj_close AS exit_price,

        p2.adj_close / p1.adj_close - 1
            AS holding_return

    FROM portfolio_weights AS w

    INNER JOIN holding_periods AS h
        ON w.signal_date = h.signal_date

    INNER JOIN prices AS p1
        ON w.ticker = p1.ticker
        AND h.entry_date = p1.trade_date

    INNER JOIN prices AS p2
        ON w.ticker = p2.ticker
        AND h.exit_date = p2.trade_date;

CREATE OR REPLACE VIEW gross_strategy_returns AS

    SELECT
        signal_date,
        entry_date,
        exit_date,

        SUM(target_weight * holding_return)
            AS strategy_gross_return,

        MAX(holding_return) FILTER (
            WHERE ticker = 'SPY'
        ) AS benchmark_return,

        AVG(holding_return)
            AS equal_weight_return

    FROM holding_returns

    GROUP BY signal_date, entry_date, exit_date;
