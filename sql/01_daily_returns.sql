-- Selected SQL from the notebook; requires upstream tables/views.

CREATE OR REPLACE VIEW daily_returns AS

    WITH lagged_prices AS (
        SELECT
            ticker,
            trade_date,
            adj_close,

            LAG(adj_close) OVER (
                PARTITION BY ticker
                ORDER BY trade_date
            ) AS previous_close

        FROM prices
    )

    SELECT
        ticker,
        trade_date,
        adj_close,
        previous_close,

        adj_close / previous_close - 1
            AS simple_return,

        LN(adj_close / previous_close)
            AS log_return

    FROM lagged_prices;
