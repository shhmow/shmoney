-- Balance to show when Plaid reports none (0 and no holdings) for an account.
ALTER TABLE accounts ADD COLUMN manual_balance REAL;
