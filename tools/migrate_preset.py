"""Migrate v0.4.0 MT5 presets without overwriting the original."""
import argparse
import codecs
from pathlib import Path

BASELINE = 'ddd09500f0dd4e173b82d2e38e640943f6cfce9c'
LEGACY_DEFAULTS = {
    'Macro_Timeframe': '16408', 'Pivot_Timeframe': '16385', 'Micro_Timeframe': '3',
    'Pivot_Type': '2', 'Entry_Mode': '1', 'Standard_Deviation': '2.0',
    'Initial_Lot': '0.0', 'Grid_Max_Levels': '6', 'Fixed_TP_Max_Level': '2',
    'Recovery_Offset_Levels': '2', 'Trailing_Offset_Levels': '1',
    'Invalidation_Offset_Levels': '1', 'Market_Regime_Filter': 'true',
    'Max_Grid_Loss_Money': '0.0', 'Magic_Number': '26112801',
    'Show_Visuals': 'true', 'Research_Debug': 'false', 'Exit_Policy': '0',
    'Profit_Lock_Percent': '50.0', 'Planning_Policy': '0', 'Grid_Risk_Percent': '2.0',
}
NEW_FIELDS = {
    'Timeframe_Profile': '0', 'Use_Macro_Timeframe_Override': 'true',
    'Use_Pivot_Timeframe_Override': 'true', 'Use_Micro_Timeframe_Override': 'true',
    'Max_Grid_Entries': '8', 'Account_Risk_Percent': '4.0',
}


def migrate(source: Path, destination: Path, revision: str, accept_defaults: bool):
    raw = source.read_bytes()
    encoding = 'utf-8'
    for bom, name in ((codecs.BOM_UTF16_LE, 'utf-16-le'),
                      (codecs.BOM_UTF16_BE, 'utf-16-be'), (codecs.BOM_UTF8, 'utf-8')):
        if raw.startswith(bom):
            raw, encoding, prefix = raw[len(bom):], name, bom
            break
    else:
        prefix = b''
    original = raw.decode(encoding)
    if '\x00' in original:
        raise ValueError('Unsupported preset encoding; expected UTF-8 or BOM-marked UTF-16')
    seen = {}
    for line in original.splitlines():
        if not line.strip() or line.lstrip().startswith(';'):
            continue
        key, sep, value = line.partition('=')
        key = key.strip()
        if not sep or not value.strip() or key in seen:
            raise ValueError(f'Malformed or duplicate field: {key}')
        seen[key] = value
    if revision != BASELINE:
        raise ValueError('Unknown source revision; only the pinned v0.4.0 baseline is supported')
    unknown = seen.keys() - LEGACY_DEFAULTS.keys()
    if unknown:
        raise ValueError('Unknown fields: ' + ', '.join(sorted(unknown)))
    for key, allowed in (('Planning_Policy', {'0', '1', '2'}),
                         ('Exit_Policy', {'0', '1'})):
        if key in seen:
            parts = seen[key].split('||')
            values = [parts[0].strip()]
            if len(parts) == 5 and parts[4].strip().upper() == 'Y':
                values.extend((parts[1].strip(), parts[3].strip()))
            if any(value not in allowed for value in values):
                raise ValueError(f'Unsupported legacy {key} value or optimization range')
    missing = LEGACY_DEFAULTS.keys() - seen.keys()
    assumptions = [f'{key}={value}' for key, value in LEGACY_DEFAULTS.items() if key in missing]
    if assumptions and not accept_defaults:
        raise ValueError('Missing fields; proposed baseline assumptions: ' + ', '.join(assumptions)
                         + '; review and rerun with --accept-defaults to confirm')
    newline = '\r\n' if '\r\n' in original else '\n'
    additions = assumptions + [f'{key}={value}' for key, value in NEW_FIELDS.items()]
    separator = '' if not original or original.endswith(('\n', '\r')) else newline
    output = original + separator + newline.join(additions) + newline
    with destination.open('xb') as stream:
        stream.write(prefix + output.encode(encoding))
    if assumptions:
        print('Confirmed baseline assumptions: ' + ', '.join(assumptions))
    print('Migrated preset; new safety constraint Account_Risk_Percent=4.0 may reject exposure.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('destination', type=Path)
    parser.add_argument('--source-revision', required=True)
    parser.add_argument('--accept-defaults', action='store_true')
    args = parser.parse_args()
    try:
        migrate(args.source, args.destination, args.source_revision, args.accept_defaults)
    except (OSError, UnicodeError, ValueError) as exc:
        parser.exit(1, f'Migration refused: {exc}\n')


if __name__ == '__main__':
    main()
