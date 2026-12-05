"""Migrate known MT5 presets into the simplified v0.5.0 input contract."""
import argparse
import codecs
from pathlib import Path

BASELINE = 'ddd09500f0dd4e173b82d2e38e640943f6cfce9c'
CANDIDATES = {'e22d84b4e25cc39201171ae0ef1a64c076c55460',
              'f71456bef81cab5aa053ccddb0eff0d0bf72fc6e'}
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
CANDIDATE_DEFAULTS = dict(LEGACY_DEFAULTS, Timeframe_Profile='0',
                          Use_Macro_Timeframe_Override='false',
                          Use_Pivot_Timeframe_Override='false',
                          Use_Micro_Timeframe_Override='false',
                          Max_Grid_Entries='8', Account_Risk_Percent='4.0',
                          Planning_Policy='3', Exit_Policy='1', Grid_Risk_Percent='1.0')
PUBLIC_FIELDS = (
    'Planning_Policy', 'Timeframe_Profile', 'Standard_Deviation',
    'Max_Grid_Entries', 'Initial_Lot', 'Grid_Risk_Percent', 'Account_Risk_Percent',
    'Max_Grid_Loss_Money', 'Recovery_Offset_Levels', 'Invalidation_Offset_Levels',
    'Profit_Lock_Percent', 'Magic_Number', 'Show_Visuals', 'Research_Debug',
)
PROFILES = {'INTRADAY': ('16408', '16388', '15'), 'SCALPER': ('16392', '16385', '3')}
PROFILE_IDS = {'0': 'INTRADAY', '1': 'SCALPER'}
TF_FIELDS = ('Macro_Timeframe', 'Pivot_Timeframe', 'Micro_Timeframe')
OVERRIDES = tuple('Use_' + field + '_Override' for field in TF_FIELDS)
INTERNAL_DEFAULTS = {'Pivot_Type': '2', 'Entry_Mode': '1', 'Grid_Max_Levels': '6',
                     'Fixed_TP_Max_Level': '2', 'Trailing_Offset_Levels': '1',
                     'Market_Regime_Filter': 'true'}


def parts(key, value):
    fields = value.split('||')
    if len(fields) not in (1, 5) or any(not item.strip() for item in fields):
        raise ValueError(f'Malformed value or optimization fields: {key}')
    if len(fields) == 5 and fields[4].strip().upper() not in ('Y', 'N'):
        raise ValueError(f'Invalid optimization flag: {key}')
    return fields


def current(key, values):
    return parts(key, values[key])[0].strip()


def optimized(key, values):
    fields = parts(key, values[key])
    return len(fields) == 5 and fields[4].strip().upper() == 'Y'


def validate_enum(key, values, allowed):
    fields = parts(key, values[key])
    candidates = [fields[0].strip()]
    if optimized(key, values):
        candidates.extend((fields[1].strip(), fields[3].strip()))
    if any(value not in allowed for value in candidates):
        raise ValueError(f'Unsupported {key} value or optimization range')
    return candidates


def migrate(source: Path, destination: Path, revision: str, accept_defaults: bool,
            profile=None, accept_normalization=False):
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
    seen, comments = {}, []
    for line in original.splitlines():
        if not line.strip() or line.lstrip().startswith(';'):
            comments.append(line)
            continue
        key, sep, value = line.partition('=')
        key = key.strip()
        if not sep or not value.strip() or key in seen:
            raise ValueError(f'Malformed or duplicate field: {key}')
        parts(key, value)
        seen[key] = value
    if revision == BASELINE:
        defaults = LEGACY_DEFAULTS
    elif revision in CANDIDATES:
        defaults = CANDIDATE_DEFAULTS
    else:
        raise ValueError('Unknown source revision; only pinned baseline/candidate revisions are supported')
    unknown = seen.keys() - defaults.keys()
    if unknown:
        raise ValueError('Unknown fields: ' + ', '.join(sorted(unknown)))
    assumptions = [f'{key}={value}' for key, value in defaults.items() if key not in seen]
    if assumptions and not accept_defaults:
        raise ValueError('Missing fields; proposed baseline assumptions: ' + ', '.join(assumptions)
                         + '; review and rerun with --accept-defaults to confirm')
    values = dict(defaults, **seen)
    policies = validate_enum('Planning_Policy', values, {'0', '1', '2'} if revision == BASELINE else {'0', '1', '2', '3'})
    validate_enum('Exit_Policy', values, {'0', '1'})
    warnings = []
    old_profile = None
    if revision == BASELINE:
        triplet = tuple(current(key, values) for key in TF_FIELDS)
    else:
        validate_enum('Timeframe_Profile', values, PROFILE_IDS.keys())
        old_profile = PROFILE_IDS[current('Timeframe_Profile', values)]
        triplet = list(PROFILES[old_profile])
        for i, flag in enumerate(OVERRIDES):
            validate_enum(flag, values, {'true', 'false'})
            if current(flag, values) == 'true':
                triplet[i] = current(TF_FIELDS[i], values)
        triplet = tuple(triplet)
    matching = next((name for name, tf in PROFILES.items() if tf == triplet), None)
    if matching is None and profile is None:
        raise ValueError('Unsupported effective triplet ' + '/'.join(triplet)
                         + '; select --profile INTRADAY or SCALPER and confirm --accept-normalization')
    chosen = profile or matching
    if chosen != matching:
        warnings.append('Effective timeframe triplet ' + '/'.join(triplet) + ' changes to ' + chosen)
    for key in TF_FIELDS + (OVERRIDES if revision != BASELINE else ()):
        if optimized(key, values):
            warnings.append(f'{key}: retired optimization range removed')
    for key, target in INTERNAL_DEFAULTS.items():
        if current(key, values) != target or optimized(key, values):
            warnings.append(f'{key}: {values[key]} changes to internal {target}')
    # A mixed old planner sweep may have used one exit policy across all
    # planners. The new interface pairs exit policy with planner.
    exits = {'1' if policy == '3' else '0' for policy in policies}
    if exits != {current('Exit_Policy', values)} or optimized('Exit_Policy', values):
        warnings.append(f'Exit_Policy: {values["Exit_Policy"]} changes to planner-specific default')
    profile_value = '0' if chosen == 'INTRADAY' else '1'
    if old_profile == chosen and matching == chosen and not any(current(flag, values) == 'true' or optimized(flag, values) for flag in OVERRIDES):
        profile_value = values['Timeframe_Profile']
    elif old_profile is not None and optimized('Timeframe_Profile', values):
        warnings.append('Timeframe_Profile: optimization range cannot be preserved with normalized overrides/profile')
    if warnings and not accept_normalization:
        raise ValueError('Normalization required: ' + '; '.join(warnings)
                         + '; review and rerun with --accept-normalization')
    output = dict(values, Timeframe_Profile=profile_value)
    output.setdefault('Max_Grid_Entries', '8')
    output.setdefault('Account_Risk_Percent', '4.0')
    newline = '\r\n' if '\r\n' in original else '\n'
    lines = comments + [f'{key}={output[key]}' for key in PUBLIC_FIELDS]
    with destination.open('xb') as stream:
        stream.write(prefix + (newline.join(lines) + newline).encode(encoding))
    if assumptions:
        print('Confirmed baseline assumptions: ' + ', '.join(assumptions))
    if warnings:
        print('Confirmed normalization: ' + '; '.join(warnings))
    print('Retired fields (not written): ' + ', '.join(sorted(values.keys() - set(PUBLIC_FIELDS))))
    print('Resolved profile: ' + chosen + '; new safety constraint Account_Risk_Percent may reject exposure.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('destination', type=Path)
    parser.add_argument('--source-revision', required=True)
    parser.add_argument('--accept-defaults', action='store_true')
    parser.add_argument('--profile', choices=tuple(PROFILES))
    parser.add_argument('--accept-normalization', action='store_true')
    args = parser.parse_args()
    try:
        migrate(args.source, args.destination, args.source_revision, args.accept_defaults,
                args.profile, args.accept_normalization)
    except (OSError, UnicodeError, ValueError) as exc:
        parser.exit(1, f'Migration refused: {exc}\n')


if __name__ == '__main__':
    main()
