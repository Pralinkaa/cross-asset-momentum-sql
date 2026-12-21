-- Selected SQL from the notebook; requires upstream tables/views.

CREATE OR REPLACE VIEW momentum_signals AS

    WITH historical_prices AS (
        SELECT
            ticker,
            month,
            month_end_date,
            month_end_price,

            LAG(month_end_price, 6) OVER (
                PARTITION BY ticker
                ORDER BY month
            ) AS price_6m_ago

        FROM monthly_returns
    )

    SELECT
        ticker,
        month,
        month_end_date,
        month_end_price,
        price_6m_ago,

        month_end_price / price_6m_ago - 1
            AS momentum_6m

    FROM historical_prices;

CREATE OR REPLACE VIEW momentum_rankings AS

    SELECT
        ticker,
        month,
        month_end_date,
        momentum_6m,

        ROW_NUMBER() OVER (
            PARTITION BY month
            ORDER BY momentum_6m DESC, ticker ASC
        ) AS momentum_rank

    FROM momentum_signals

    WHERE momentum_6m IS NOT NULL;

CREATE OR REPLACE VIEW portfolio_weights AS

    SELECT
        r.month,
        r.month_end_date AS signal_date,
        r.ticker,
        a.asset_class,
        r.momentum_6m,
        r.momentum_rank,

        CASE
            WHEN r.momentum_rank <= 2 THEN 0.5
            ELSE 0.0
        END AS target_weight

    FROM momentum_rankings AS r

    INNER JOIN assets AS a
        ON r.ticker = a.ticker;
