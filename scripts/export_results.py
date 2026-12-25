"""Export results, draw the chart and fill the README. Every number in the README comes from results/headline.json."""
import json
import pathlib
import re

import duckdb

ROOT = pathlib.Path(__file__).resolve().parents[1]
RES = ROOT / "results"
RES.mkdir(exist_ok=True)
con = duckdb.connect(str(ROOT / "data" / "recon.duckdb"), read_only=True)


def one(sql: str) -> dict:
    cur = con.execute(sql)
    row = cur.fetchone()
    return dict(zip([d[0] for d in cur.description], row))


head = one("from headline")
head |= one("select bank_lines - matched_lines as open_lines from headline")
head |= one("select count(*) as ledger_entries, count(distinct account) as currencies from stg_ledger_entries")
head |= one("select match_rate as shortcut_match_rate, wrong_rate as shortcut_wrong_rate, wrong_lines as shortcut_wrong_lines from baseline_amount_and_date")
head |= one("""select max(wrong_rate) filter (where guess like 'oldest%') as oldest_wrong_rate, max(wrong_rate) filter (where guess like 'closest%') as closest_wrong_rate,
    max(extra_lines_matched) as guess_lines, max(extra_lines_matched) / (select bank_lines from headline) as guess_gain from rejected_guessing_rules""")
head |= one("""select max(share_of_open) filter (where open_reason = 'several equal candidates') as equal_share_of_open,
    max(bank_lines) filter (where open_reason = 'possible duplicate payment') as duplicate_lines from open_reasons""")
head |= one("""select sum(lines_matched) filter (where step = 1) / any_value(h.bank_lines) as step1_share,
    sum(lines_matched) filter (where step = 4) / any_value(h.bank_lines) as step4_share from gain_per_step cross join headline as h""")
head |= one("""with c as (select s.payer, count(*) as n from fct_bank_lines as b join stg_bank_lines as s using (line_id)
    where b.open_reason = 'several equal candidates' group by s.payer order by n desc)
    select (select sum(n) from (from c limit 12)) / sum(n) as equal_top12_share from c""")
head |= one(f"""select count(*) as other_sets, sum(wrong_lines)::int as other_wrong, sum(matched_lines)::int as other_matched,
    min(match_rate) as other_min, max(match_rate) as other_max, (sum(matched_lines) / sum(wrong_lines))::int as one_wrong_in from '{RES}/stability.csv'""")
(RES / "headline.json").write_text(json.dumps(head, indent=2) + "\n")

for t, order in {"gain_per_step": "step, rule", "result_by_situation": "bank_lines desc", "ageing": "side, items desc", "open_reasons": "bank_lines desc",
                 "baseline_amount_and_date": "1", "rejected_guessing_rules": "guess"}.items():
    con.execute(f"copy (from {t} order by {order}) to '{RES / t}.csv'")

# --- chart: how each step adds to the matched share -----------------------------------------------------------------
LABEL = {0: "Bounced payments paired", 1: "Exact: reference, amount, day", 2: "Tolerant: days, fee, exchange rate", 3: "One to many", 4: "Similar text"}
rows = con.execute("select step, sum(share_of_statement) from gain_per_step group by step order by step").fetchall()
W, LEFT, TOP, ROW, BAR, PLOT = 860, 260, 88, 38, 20, 520
FILL, OPEN, INK, MUTED, GRID = "#257de0", "#b8b8b8", "#191919", "#666666", "#e6e6e6"
H = TOP + ROW * (len(rows) + 1) + 48
s = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" role="img" aria-label="Share of bank lines matched by each step" '
     f'font-family="Helvetica, Arial, sans-serif"><rect width="{W}" height="{H}" fill="#ffffff"/>',
     f'<text x="20" y="32" font-size="18" font-weight="600" fill="{INK}">Exact matching settles {head["step1_share"]:.0%} of the statement; all steps together settle {head["match_rate"]:.0%}</text>',
     f'<text x="20" y="54" font-size="13" fill="{MUTED}">Share of bank lines settled by each step, in the order the steps run (synthetic data)</text>']
for v in range(0, 101, 20):
    x = LEFT + PLOT * v / 100
    s.append(f'<line x1="{x:.1f}" x2="{x:.1f}" y1="{TOP - 8}" y2="{H - 44}" stroke="{GRID}"/>'
             f'<text x="{x:.1f}" y="{H - 28}" font-size="11" fill="{MUTED}" text-anchor="middle">{v}%</text>')
start = 0.0
for i, (label, share, color) in enumerate([(LABEL[k], v, FILL) for k, v in rows] + [("Left for a person", 1 - sum(v for _, v in rows), OPEN)]):
    y, x, w = TOP + ROW * i, LEFT + PLOT * start, PLOT * share
    inside = x + w + 50 > W
    s.append(f'<text x="{LEFT - 10}" y="{y + 15}" font-size="12.5" fill="{INK}" text-anchor="end">{label}</text>'
             f'<rect x="{x:.1f}" y="{y}" width="{w:.1f}" height="{BAR}" rx="3" fill="{color}"/>'
             f'<text x="{x - 7 if inside else x + w + 7:.1f}" y="{y + 15}" font-size="12" fill="{INK}" text-anchor="{"end" if inside else "start"}">{share:.1%}</text>')
    start += share
s.append(f'<text x="20" y="{H - 8}" font-size="11" fill="{MUTED}">{head["bank_lines"]:,} bank lines in three currencies, own calculation.</text></svg>')
(ROOT / "docs" / "gain_per_step.svg").write_text("\n".join(s) + "\n")

# --- README ---------------------------------------------------------------------------------------------------------
template = (ROOT / "docs" / "README.template.md").read_text()
(ROOT / "README.md").write_text(re.sub(r"\{\{(\w+)\|([^}]+)\}\}", lambda m: format(head[m.group(1)], m.group(2)), template))
print(json.dumps(head, indent=1))
