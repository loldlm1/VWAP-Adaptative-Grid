"""Stream a private schema-4/5 research CSV; report integrity, not an economic gate."""
import argparse
import csv
import json
from collections import Counter, defaultdict
from decimal import Decimal, InvalidOperation

FIELDS = ['seq','time_msc','basket','event','level','bid','ask','detail']


def number(value):
    n = Decimal(value)
    if not n.is_finite():
        raise ValueError('unknown numeric value')
    return n


def analyze(stream):
    reader = csv.DictReader(stream, strict=True)
    counts = Counter()
    deals = defaultdict(Decimal)
    deal_counts = Counter()
    unknown = set()
    closed = {}
    censored = set()
    errors = []
    schema, end, rows = None, False, 0
    def issue(message):
        if len(errors) < 100:
            errors.append(message)
    if reader.fieldnames != FIELDS:
        issue('Invalid CSV header')
    try:
        for row in reader:
            rows += 1
            try:
                if None in row or any(v is None for v in row.values()):
                    raise ValueError('Malformed row')
                if int(row['seq']) != rows:
                    issue(f'Noncontiguous sequence at row {rows}')
                if end:
                    issue('Rows after RUN_END')
                event, basket = row['event'], int(row['basket'])
                fields = dict(p.split('=', 1) for p in row['detail'].split(';') if '=' in p)
                counts[event] += 1
                if event == 'RUN':
                    schema = fields.get('schema')
                    if rows != 1 or schema not in ('4', '5'):
                        issue('Invalid RUN provenance')
                elif event == 'RUN_END':
                    end = True
                    if fields.get('complete') != '1' or (schema == '5' and int(fields.get('rows', '-1')) != rows):
                        issue('Invalid RUN_END')
                elif event == 'DEAL':
                    try:
                        deals[basket] += sum((number(fields[k]) for k in ('profit','commission','fee','swap')), Decimal(0))
                        deal_counts[basket] += 1
                    except (KeyError, InvalidOperation, ValueError):
                        unknown.add(basket)
                elif event == 'DEAL_HISTORY_MISSING':
                    unknown.add(basket)
                elif event == 'BASKET_CLOSED':
                    if basket in closed:
                        issue(f'Duplicate close: {basket}')
                    closed[basket] = number(fields['net'])
                elif event == 'BASKET_CENSORED':
                    censored.add(basket)
            except (KeyError, ValueError, InvalidOperation, TypeError) as exc:
                issue(f'Invalid row {rows}: {exc}')
    except csv.Error as exc:
        issue(f'CSV parse failure: {exc}')
    if counts['RUN'] != 1 or counts['RUN_END'] != 1 or not end:
        issue('Missing or repeated RUN/RUN_END')
    for basket, net in closed.items():
        if basket in unknown or not deal_counts[basket] or abs(net-deals[basket]) > Decimal('0.000001'):
            issue(f'Unreconciled closed ledger: {basket}')
    if censored.intersection(closed):
        issue('Closed and censored identities overlap')
    return {'schema':schema, 'rows':rows, 'integrity_ok':not errors, 'errors':errors,
            'closed_baskets':len(closed), 'censored_baskets':len(censored),
            'realized_net':str(sum(closed.values(), Decimal(0))) if not errors else None,
            'events':dict(counts), 'equity_drawdown':None}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('csv_file')
    args = parser.parse_args()
    with open(args.csv_file, encoding='utf-8-sig', newline='') as stream:
        result = analyze(stream)
    print(json.dumps(result, indent=2))
    return 0 if result['integrity_ok'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
