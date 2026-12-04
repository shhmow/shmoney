-- The Taxes tab reads payments from a category named "Taxes". Seed it for
-- databases that do not have one yet (a no-op where it already exists).
INSERT INTO categories (name, kind, color, sort)
SELECT 'Taxes', 'expense', 'c2', 14
WHERE NOT EXISTS (SELECT 1 FROM categories WHERE name = 'Taxes');
