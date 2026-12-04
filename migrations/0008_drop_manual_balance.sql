-- The manual balance override (0007) was removed; balances come from Plaid only.
ALTER TABLE accounts DROP COLUMN manual_balance;
