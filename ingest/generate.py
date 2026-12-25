"""Generate one year of synthetic bank lines and ledger entries with known errors, and keep the right answers in a separate table.

RECON_SEED picks the data set. RECON_UNKNOWN=1 adds error types the matching rules were never built for.
The names, amounts and exchange rates are invented.
"""
import csv
import datetime as dt
import math
import os
import pathlib
import random

import duckdb

ROOT = pathlib.Path(__file__).resolve().parents[1]
rnd = random.Random(int(os.environ.get("RECON_SEED", "2026")))
START, END = dt.date(2025, 1, 1), dt.date(2025, 12, 31)
CURRENCIES = {"EUR": 0.60, "USD": 0.25, "GBP": 0.15}
FEES = [1.5, 4.0, 7.5, 15.0, 25.0]
# share of ledger transactions by what happens to them on the way to the bank statement
SCENARIOS = {"none": 0.43, "date shift": 0.20, "no reference": 0.09, "fee": 0.05, "exchange rate": 0.04, "misspelled": 0.05, "batch payment": 0.02,
             "split payment": 0.02, "reversed": 0.015, "duplicate": 0.01, "missing on bank": 0.025, "missing in ledger": 0.02,
             "old reference quoted": 0.015, "paid by another company": 0.015}

bank, ledger, truth, rates = [], [], [], {}


def daily_rates():
    level = {"EUR": 1.0, "USD": 0.92, "GBP": 1.17}  # value of one unit in EUR
    day = START - dt.timedelta(days=40)
    while day <= END + dt.timedelta(days=40):
        for cur in ("USD", "GBP"):
            level[cur] *= math.exp(rnd.gauss(0, 0.004))
        for cur in CURRENCIES:
            rates[day, cur] = level[cur]
        day += dt.timedelta(days=1)


def make_names(n):
    first = ["VEL", "MOR", "TAR", "KEL", "BRO", "SIN", "LUM", "ORA", "PEN", "DAX", "FEN", "GRI", "HOL", "JUN", "NOR", "RUV", "ZEL", "CAM", "WIS", "ELD"]
    second = ["MORA", "VIK", "DANE", "LOW", "TERA", "NIX", "GARD", "BERO", "STAL", "QUIN", "RIDE", "FORD", "LINE", "MARK", "VALE"]
    kind = ["FOODS", "LOGISTICS", "TRADING", "ENERGY", "PACKAGING", "SERVICES", "TOOLS", "MEDIA", "TEXTILES", "PAPER"]
    names = [f"{a}{b} {c}" for a in first for b in second for c in kind]
    return rnd.sample(names, n)


def amount():
    if rnd.random() < 0.10:  # price-list amounts that many customers share
        return rnd.choice([49.0, 99.0, 150.0, 250.0, 500.0, 1000.0])
    return round(min(max(rnd.lognormvariate(6.6, 1.3), 15), 250_000), 2)


def shift(p=0.6):
    if rnd.random() > p:
        return 0
    return rnd.choices([1, 2, 3, 4, 5, 7, 9, 14], [38, 24, 14, 8, 6, 5, 3, 2])[0]


def misspell(text):
    i = rnd.randrange(1, len(text) - 1)
    return rnd.choice([text[:i] + text[i + 1] + text[i] + text[i + 2:], text[:i] + text[i + 1:], text[:i] + rnd.choice("AEIOSTRN" if text[i].isalpha() else "0123456789") + text[i + 1:]])


def describe(name, ref=None, prefix=None):
    if ref is None:
        return f"{prefix or rnd.choice(['SEPA CT', 'TRANSFER', 'PAYMENT'])} {name}"
    number = ref if rnd.random() < 0.8 else ref.replace("INV-", "INV ")
    return " ".join([prefix or rnd.choice(["SEPA CT", "TRANSFER", "PAYMENT"]), *rnd.sample([name, number], 2)])


def add_ledger(cur, day, value, name, original=None):
    entry = f"L{len(ledger) + 1:06d}"
    ref = f"INV-{next_ref():06d}"
    oc, oa = original or (cur, value)
    ledger.append([entry, cur, day, round(value, 2), name, ref, oc, round(oa, 2)])
    return entry, ref


def add_bank(cur, day, value, text, entries, kind):
    if day > END:  # not on this year's statement
        for e in entries:
            truth.append([None, e, "not yet on statement"])
        return None
    line = f"B{rnd.getrandbits(40):010x}"
    bank.append([line, cur, day, round(value, 2), text])
    for e in entries or [None]:
        truth.append([line, e, kind])
    return line


_ref = 100000


def next_ref():
    global _ref
    _ref += rnd.randint(1, 4)
    return _ref


def business_day(day):
    return day + dt.timedelta(days={5: 2, 6: 1}.get(day.weekday(), 0))


def transaction(kind, names):
    name = rnd.choice(names)
    cur = rnd.choices(list(CURRENCIES), list(CURRENCIES.values()))[0]
    day = business_day(START + dt.timedelta(days=rnd.randrange(0, 365)))
    sign = 1 if rnd.random() < 0.7 else -1
    value = amount() * sign
    if kind == "missing in ledger":
        text = rnd.choice(["BANK CHARGES", "INTEREST", None]) or describe(name)
        value = value if text not in ("BANK CHARGES", "INTEREST") else -round(rnd.uniform(3, 90), 2) if text == "BANK CHARGES" else round(rnd.uniform(1, 60), 2)
        return add_bank(cur, day, value, text, [], kind)
    if kind == "batch payment":
        n = rnd.randint(2, 6)
        parts = [add_ledger(cur, business_day(day - dt.timedelta(days=rnd.randrange(0, 8))), amount() * sign, name) for _ in range(n)]
        total = sum(ledger[-n + i][3] for i in range(n))
        return add_bank(cur, day, total, describe(name, prefix=rnd.choice(["BATCH", "COLLECTIVE PAYMENT"])), [p[0] for p in parts], kind)
    if kind == "exchange rate":
        other = rnd.choice([c for c in CURRENCIES if c != cur])
        booked = value * rates[day, other] / rates[day, cur]
        entry, ref = add_ledger(cur, day, booked, name, (other, value))
        paid = day + dt.timedelta(days=shift(0.9))
        real = value * rates[paid, other] / rates[paid, cur] * (1 - rnd.uniform(0.001, 0.008) * sign)
        return add_bank(cur, paid, real, describe(name, ref), [entry], kind)
    entry, ref = add_ledger(cur, day, value, name)
    if kind == "missing on bank":
        return truth.append([None, entry, kind])
    if kind == "none":
        return add_bank(cur, day, value, describe(name, ref), [entry], kind)
    paid = day + dt.timedelta(days=shift(1.0 if kind == "date shift" else 0.6))
    if kind == "date shift":
        return add_bank(cur, paid, value, describe(name, ref), [entry], kind)
    if kind == "no reference":
        return add_bank(cur, paid, value, describe(name), [entry], kind)
    if kind == "fee":
        fee = rnd.choice(FEES) if rnd.random() < 0.85 else round(rnd.uniform(2, 40), 2)  # some foreign banks charge their own price
        return add_bank(cur, paid, value - fee, describe(name, ref), [entry], kind)
    if kind == "misspelled":
        r, n = rnd.choice([(misspell(ref[4:]), name), (None, misspell(name)), (misspell(ref[4:]), misspell(name))])
        return add_bank(cur, paid, value, describe(n, r and "INV-" + r), [entry], kind)
    if kind == "split payment":
        cuts = sorted(rnd.uniform(0.2, 0.8) for _ in range(rnd.choice([1, 1, 2])))
        parts = [round(value * (b - a), 2) for a, b in zip([0, *cuts], [*cuts, 1])]
        parts[-1] = round(value - sum(parts[:-1]), 2)
        with_ref = rnd.random() < 0.8
        for p in parts:
            add_bank(cur, paid, p, describe(name, ref if with_ref else None, prefix="PART PAYMENT"), [entry], kind)
            paid += dt.timedelta(days=rnd.randint(0, 4))
        return None
    if kind == "duplicate":
        text, gap = describe(name, ref), rnd.randint(0, 3)
        first = add_bank(cur, paid, value, text, [entry], kind)
        second = add_bank(cur, paid + dt.timedelta(days=gap), value, text, [], "duplicate, second copy")
        if first and second and gap == 0 and second < first:  # two identical lines on one day: call the first in the file the original
            bank[-2][0], bank[-1][0] = second, first
            truth[-2][0], truth[-1][0] = second, first
        return None
    if kind == "old reference quoted":  # the customer copies the number of an earlier invoice
        earlier = [e[5] for e in ledger[-4000:] if e[4] == name and e[1] == cur and e[0] != entry]
        return add_bank(cur, paid, value, describe(name, rnd.choice(earlier) if earlier else ref), [entry], kind)
    if kind == "paid by another company":  # a parent company or a payment service pays the bill
        return add_bank(cur, paid, value, describe(rnd.choice(names), ref if rnd.random() < 0.5 else None), [entry], kind)
    if kind == "reversed":
        back = paid + dt.timedelta(days=rnd.randint(1, 6))
        repaid = rnd.random() < 0.5
        add_bank(cur, paid, value, describe(name, ref), [], "reversed")
        add_bank(cur, back, -value, describe(name, ref if rnd.random() < 0.7 else None, prefix="REVERSAL"), [], "reversed")
        if repaid:
            return add_bank(cur, back + dt.timedelta(days=rnd.randint(1, 5)), value, describe(name, ref), [entry], "paid again after reversal")
        return truth.append([None, entry, "reversed, still unpaid"])


def unknown_error(kind, names):
    """Errors the rules do not know. The right answer is always: leave it for a person."""
    name, other = rnd.sample(names, 2)
    cur = rnd.choice(list(CURRENCIES))
    day = business_day(START + dt.timedelta(days=rnd.randrange(0, 340)))
    value = round(rnd.uniform(1200, 9800), 2)
    if kind == "digits swapped":
        text = f"{value:.2f}"
        i = rnd.choice([k for k in range(3) if text[k] != text[k + 1]] or [0])
        entry, ref = add_ledger(cur, day, value, name)
        add_bank(cur, day, float(text[:i] + text[i + 1] + text[i] + text[i + 2:]), describe(name, ref), [], "unknown: " + kind)
    elif kind == "wrong account":
        entry, ref = add_ledger(cur, day, value, name)
        add_bank(rnd.choice([c for c in CURRENCIES if c != cur]), day, value, describe(name, ref), [], "unknown: " + kind)
    else:  # one payer settles invoices of two different customers
        entry, ref = add_ledger(cur, day, value, name)
        e2, _ = add_ledger(cur, day, round(value * 0.6, 2), other)
        add_bank(cur, day, value + round(value * 0.6, 2), describe(name, ref), [], "unknown: " + kind)
        truth.append([None, e2, "unknown: " + kind])
    truth.append([None, entry, "unknown: " + kind])


daily_rates()
companies = make_names(420)
for k in rnd.choices(list(SCENARIOS), list(SCENARIOS.values()), k=int(os.environ.get("RECON_SIZE", "15000"))):
    transaction(k, companies)
for name in rnd.sample(companies, 40):  # subscriptions: the same amount every month, without a reference
    price = rnd.choice([99.0, 250.0, 480.0, 1250.0])
    for month in range(1, 13):
        due = dt.date(2025, month, 3)
        e, _ = add_ledger("EUR", due, price, name)
        add_bank("EUR", due + dt.timedelta(days=shift()), price, describe(name), [e], "no reference")
for name in rnd.sample(companies, 12):  # weekly deliveries: the same amount every week, sometimes skipped or paid late
    price = rnd.choice([99.0, 180.0, 320.0])
    for week in range(52):
        due = dt.date(2025, 1, 6) + dt.timedelta(days=7 * week)
        e, _ = add_ledger("EUR", due, price, name)
        if rnd.random() < 0.05:
            truth.append([None, e, "missing on bank"])
        else:
            add_bank("EUR", due + dt.timedelta(days=shift(0.7)), price, describe(name), [e], "weekly, no reference")
if os.environ.get("RECON_UNKNOWN"):
    for k in ("digits swapped", "wrong account", "two customers in one payment"):
        for _ in range(100):
            unknown_error(k, companies)

con = duckdb.connect(str(ROOT / os.environ.get("RECON_DB", "data/recon.duckdb")))
con.execute("create schema if not exists raw")
tables = {
    "bank_lines": ("line_id varchar, account varchar, value_date date, amount decimal(18,2), description varchar", sorted(bank, key=lambda r: (r[2], r[0]))),
    "ledger_entries": ("entry_id varchar, account varchar, posting_date date, amount decimal(18,2), counterparty varchar, reference varchar, "
                       "original_currency varchar, original_amount decimal(18,2)", ledger),
    "exchange_rates": ("rate_date date, currency varchar, eur_per_unit double", [[d, c, r] for (d, c), r in rates.items()]),
    "right_answers": ("line_id varchar, entry_id varchar, situation varchar", truth)}
for name, (columns, rows) in tables.items():
    path = ROOT / "data" / f"{name}.csv"
    con.execute(f"create or replace temp table t ({columns})")
    # writing through a CSV is much faster than row-by-row inserts
    with open(path, "w", newline="") as f:
        csv.writer(f).writerows(rows)
    con.execute(f"copy t from '{path}' (header false, nullstr '')")
    con.execute(f"create or replace table raw.{name} as from t")
    path.unlink()
    print(name, len(rows))
