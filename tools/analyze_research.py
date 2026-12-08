"""Stream a private schema-4/5 research CSV; report integrity, not an economic gate."""
import argparse
import csv
import json
from collections import Counter, defaultdict
from decimal import Decimal, InvalidOperation
from urllib.parse import unquote

FIELDS = ['seq','time_msc','basket','event','level','bid','ask','detail']


def number(value):
    n = Decimal(value)
    if not n.is_finite():
        raise ValueError('unknown numeric value')
    return n


def validate_cost_model(fields):
    # Old schema-5 records did not have independent rates or sample counts.
    if not any(k in fields for k in ('entry_per_lot', 'exit_per_lot', 'entry_samples', 'exit_samples')):
        return
    quality, source = fields['quality'], fields['source']
    entry, exit_rate = fields['entry_per_lot'], fields['exit_per_lot']
    entries, exits = fields['entry_samples'], fields['exit_samples']
    if quality == 'VG_COST_UNAVAILABLE':
        if entry != 'NA' or exit_rate != 'NA' or fields['per_side_lot'] != 'NA':
            raise ValueError('Unavailable cost cannot report modeled rates')
        return
    if quality not in ('VG_COST_PROVISIONAL', 'VG_COST_KNOWN'):
        raise ValueError('Invalid cost quality')
    a, b = number(entry), number(exit_rate)
    n, m = int(entries), int(exits)
    if min(a, b) < 0 or not (0 <= n <= 100 and 0 <= m <= 100):
        raise ValueError('Invalid cost rates or sample counts')
    if (quality == 'VG_COST_KNOWN') != (n > 0 and m > 0):
        raise ValueError('Observed quality requires both sides')
    expected_source = 'TWO_SIDED_HISTORY' if n and m else 'ONE_SIDED_HISTORY' if n or m else 'NO_OBSERVATIONS'
    if source == expected_source + '_AND_TESTER_EVIDENCE':
        if int(fields['as_of']) <= 0:
            raise ValueError('Invalid tariff as-of')
    elif source != expected_source or fields['as_of'] != 'NA' or (not n and not m and (a or b)):
        raise ValueError('Cost source contradicts observations')
    if fields['per_side_lot'] != 'NA' and not a == b == number(fields['per_side_lot']):
        raise ValueError('Symmetric cost field contradicts independent rates')


def selected_geometry(fields):
    """Return verified cardinality/depth from the recorded mask, not pressure."""
    try:
        mask, entries, depth = (int(fields[k]) for k in ('mask','entries','depth'))
    except (KeyError, ValueError, TypeError):
        return None
    if not (1 <= entries <= depth <= 17 and mask > 0 and mask & 1 and
            mask.bit_length() == depth and mask.bit_count() == entries):
        return None
    return entries, depth


def close_plan_metrics(fields, selection):
    """New records are explicit; historical ones need a verified selection."""
    geometry = selected_geometry(selection or {})
    additive = ('planned_entries','planned_depth','selected_fill_ratio')
    if any(k in fields for k in additive):
        entries, depth, filled = (int(fields[k]) for k in ('planned_entries','planned_depth','filled'))
        if (selection is not None and all(k in selection for k in ('mask','entries','depth')) and geometry is None):
            raise ValueError('Invalid recorded selection geometry')
        if (not 0 <= filled <= entries <= depth <= 17 or entries == 0 or
            int(fields['planned']) != depth or (geometry is not None and geometry != (entries, depth))):
            raise ValueError('Close selected count/depth contradicts frozen geometry')
        if (abs(number(fields['selected_fill_ratio']) - Decimal(filled)/entries) > Decimal('0.0000000001') or
            abs(number(fields['fill_ratio']) - Decimal(filled)/depth) > Decimal('0.0000000001')):
            raise ValueError('Invalid selected or historical fill ratio')
        return 'explicit', entries, filled
    if geometry is not None:
        entries, depth = geometry
        try:
            filled = int(fields['filled'])
            if int(fields['planned']) == depth and 0 <= filled <= entries:
                return 'derived', entries, filled
        except (KeyError, ValueError, TypeError):
            pass
    return 'unknown', 0, 0


def corridor(fields):
    origin, direction, closed_ms = (int(fields[k]) for k in ('origin','direction','closed_ms'))
    entry, invalidation, rearm = (number(fields[k]) for k in ('entry','invalidation','rearm'))
    cause = fields['cause']
    if (origin <= 0 or closed_ms <= 0 or min(entry, invalidation, rearm) <= 0 or
        cause not in ('VG_STRUCTURAL_SL','VG_STRUCTURAL_INTENT') or
        not ((direction == 1 and invalidation < entry < rearm) or
             (direction == -1 and rearm < entry < invalidation))):
        raise ValueError('Invalid structural corridor')
    return origin, direction, entry, invalidation, rearm, closed_ms, cause


def validate_opportunity_context(fields, previous, time_msc):
    opportunity, direction, quote, pivot, decision_time = previous
    index, eligible, blocked = (int(fields[k]) for k in ('initial_index','eligible_mask','blocked_mask'))
    bid, ask, prior = (number(fields[k]) for k in ('bid','ask','previous_quote'))
    if (int(fields['opportunity']) != opportunity or int(fields['direction']) != direction or
        number(fields['quote']) != quote or number(fields['pivot']) != pivot or time_msc != decision_time or
        not 0 < bid <= ask or not 0 <= index < 17 or not 0 < eligible < 1<<17 or
        not 0 <= blocked < 1<<17 or not (eligible & ~blocked & (1<<index)) or
        not (quote == ask and prior > pivot >= quote if direction == 1 else
             direction == -1 and quote == bid and prior < pivot <= quote)):
        raise ValueError('Invalid opportunity identity or crossing')
    macro, micro, closed = (int(fields[k]) for k in ('macro_anchor','micro_anchor','m1_closed'))
    if not 0 < macro <= closed or not 0 < micro <= closed or (closed+60)*1000 > time_msc:
        raise ValueError('Noncausal M1 observation')
    period, source = int(fields['pivot_period']), int(fields['pivot_source'])
    if not 0 < source < period == micro or fields['profile'] not in ('INTRADAY','SCALPER'):
        raise ValueError('Invalid causal pivot source or profile')
    if min(int(fields['macro_observations']),int(fields['micro_observations'])) <= 0:
        raise ValueError('Missing VWAP observations')
    macro_value, micro_value, sigma = (number(fields[k]) for k in ('macro','micro','sigma'))
    if sigma < 0 or not (macro_value < (bid+ask)/2 if direction == 1 else macro_value > (bid+ask)/2):
        raise ValueError('Invalid opportunity market context')
    for key in ('macro_sigma_distance','pivot_sigma_distance','bandwidth','spread','free_margin','account_volume'):
        if fields[key] != 'NA':
            number(fields[key])
    known, ready, usable, bootstrap, planning_ready, frozen, ledger = (int(fields[k]) for k in
        ('regime_known','ready','cost_usable','cost_bootstrap','planning_ready','frozen','ledger_known'))
    if any(v not in (0,1) for v in (known,ready,usable,bootstrap,planning_ready,frozen,ledger)):
        raise ValueError('Invalid opportunity flags')
    bar, seconds = int(fields['regime_bar']), int(fields['regime_seconds'])
    if known:
        if bar <= 0 or seconds <= 0 or (bar+seconds)*1000 > time_msc:
            raise ValueError('Noncausal regime observation')
        if not 0 <= number(fields['ker']) <= Decimal('1.00000001'):
            raise ValueError('Invalid adverse KER')
        number(fields['expansion']); number(fields['p80'])
    elif bar != 0 or any(fields[k] != 'NA' for k in ('ker','expansion','p80')):
        raise ValueError('Unknown regime cannot supply observations')
    quality = fields['cost_quality']
    if usable:
        if quality not in ('VG_COST_KNOWN','VG_COST_PROVISIONAL') or bootstrap != int(quality == 'VG_COST_PROVISIONAL'):
            raise ValueError('Invalid opportunity cost quality')
        if min(number(fields['entry_cost']),number(fields['exit_cost'])) < 0:
            raise ValueError('Invalid opportunity costs')
    elif any(fields[k] != 'NA' for k in ('entry_cost','exit_cost')):
        raise ValueError('Unknown costs cannot supply rates')
    if planning_ready and (not (known and ready and usable) or frozen or min(number(fields['budget']),number(fields['ceiling'])) <= 0):
        raise ValueError('Invalid ready opportunity')



def analyze(stream):
    reader = csv.DictReader(stream, strict=True)
    counts = Counter()
    deals = defaultdict(Decimal)
    deal_counts = Counter()
    unknown = set()
    closed = {}
    selected = {}
    plan_metrics = dict(explicit=0, derived=0, unknown=0, selected_entries=0, filled_entries=0)
    active_corridors = {}
    seen_origins = set()
    created_origins = set()
    restore_count = None
    memory = dict(created=0, restored=0, rearmed=0, blocked_raw_crosses=0, active=0)
    attribution_details = Counter()
    attribution_latest = {}
    attribution_unknown = 0
    operational_states = Counter()
    last_operational = None
    censored = set()
    errors = []
    schema, end, rows = None, False, 0
    search, snapshot = None, None
    incomplete_searches = 0
    context_contract, pending_context, last_context_id, contexts = False, None, 0, 0
    economic_contract, economic_candidates = False, 0
    decision_contract, contextual_decisions = False, 0
    replay_contract, active_replays = False, {}
    replay_counts = dict(started=0, exited=0, censored=0, qualified=0)
    def issue(message):
        if len(errors) < 100:
            errors.append(message)
    def finish_search():
        if search and len(search['masks']) != search['frontier']:
            issue('Incomplete search frontier: ' + search['opportunity'])
        if search and economic_contract and (search['sampled'] is None or len(search['sample']) != search['sampled']):
            issue('Incomplete economic sample: ' + search['opportunity'])
        if search and decision_contract and not search['decision']:
            issue('Missing contextual decision: ' + search['opportunity'])
        if search and replay_contract and search['sample'] != search['replay']:
            issue('Missing geometry replay start: ' + search['opportunity'])
    def finish_snapshot():
        if snapshot:
            if snapshot['slots'] != set(range(17)) or set(snapshot['prices']) != set(range(snapshot['unique'])):
                issue('Incomplete ladder snapshot: ' + snapshot['id'])
            for i, mask in snapshot['aliases'].items():
                if mask != snapshot['observed'][i]:
                    issue('Ladder alias mismatch: ' + snapshot['id'])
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
                fields = {}
                for part in row['detail'].split(';'):
                    if '=' not in part:
                        continue
                    key, value = part.split('=', 1)
                    if key in fields and schema == '5':
                        raise ValueError('Duplicate detail key: ' + key)
                    fields[key] = unquote(value) if schema == '5' or (event == 'RUN' and row['detail'].startswith('schema=5;')) else value
                if snapshot and event != 'LADDER_LEVEL':
                    finish_snapshot()
                    snapshot = None
                if restore_count is not None and event != 'CORRIDOR_RESTORED':
                    if len(active_corridors) != restore_count:
                        issue('Incomplete structural memory restore')
                    restore_count = None
                if pending_context is not None and event != 'OPPORTUNITY_CONTEXT':
                    issue('Missing opportunity context: ' + str(pending_context[0]))
                    pending_context = None
                counts[event] += 1
                if event == 'RUN':
                    schema = fields.get('schema')
                    if rows != 1 or schema not in ('4', '5'):
                        issue('Invalid RUN provenance')
                elif event == 'RUN_CONFIG':
                    context_contract = fields.get('opportunity_context') == '1'
                    economic_contract = fields.get('economic_universe') == '1'
                    replay_contract = fields.get('geometry_replay') == '1'
                    decision_contract = fields.get('contextual_decision') == '1'
                elif event == 'PLANNING_OPPORTUNITY' and context_contract and fields.get('policy') == 'ADAPTIVE_17':
                    opportunity = int(fields['opportunity'])
                    if opportunity <= last_context_id or basket != 0:
                        raise ValueError('Duplicate or unordered opportunity')
                    pending_context = (opportunity, int(fields['direction']), number(fields['quote']),
                                       number(fields['pivot']), int(row['time_msc']))
                    last_context_id = opportunity
                elif event == 'OPPORTUNITY_CONTEXT':
                    if not context_contract or pending_context is None or basket != 0 or schema != '5':
                        raise ValueError('Orphan opportunity context')
                    validate_opportunity_context(fields, pending_context, int(row['time_msc']))
                    pending_context = None
                    contexts += 1
                elif event == 'RUN_END':
                    end = True
                    if fields.get('complete') != '1' or (schema == '5' and int(fields.get('rows', '-1')) != rows):
                        issue('Invalid RUN_END')
                elif event == 'COST_MODEL' and schema == '5':
                    validate_cost_model(fields)
                elif event in ('CORRIDOR_CREATED','CORRIDOR_RESTORED','CORRIDOR_REARMED'):
                    record = corridor(fields)
                    origin, direction, entry, invalidation, rearm, closed_ms, cause = record
                    count = int(fields['count'])
                    if origin != basket or not 0 <= count <= 1024:
                        raise ValueError('Invalid structural memory identity/count')
                    if event == 'CORRIDOR_REARMED':
                        bid, ask = number(fields['bid']), number(fields['ask'])
                        observed_ms = int(fields['observed_ms'])
                        ordered = (fields['source'] == 'EXECUTABLE_TICK' and observed_ms > closed_ms)
                        same_ms = (fields['source'] == 'EXECUTABLE_TICK_SAME_MS' and observed_ms == closed_ms and
                                   origin in created_origins)
                        if (active_corridors.get(origin) != record or not (ordered or same_ms) or
                            not 0 < bid <= ask or
                            not (bid >= rearm if direction == 1 else ask <= rearm) or
                            count != len(active_corridors)-1):
                            raise ValueError('Invalid structural rearm')
                        del active_corridors[origin]
                        memory['rearmed'] += 1
                    else:
                        restored = event == 'CORRIDOR_RESTORED'
                        if (origin in seen_origins or len(active_corridors) >= 1024 or
                            fields['source'] != ('STATE_RESTORE' if restored else 'RECONCILED_CLOSE') or
                            int(fields['observed_ms']) != 0 or fields['bid'] != 'NA' or fields['ask'] != 'NA'):
                            raise ValueError('Invalid or repeated structural origin')
                        if restored:
                            if restore_count is None:
                                restore_count = count
                            if count != restore_count or count <= len(active_corridors):
                                raise ValueError('Invalid restore count')
                        elif count != len(active_corridors)+1:
                            raise ValueError('Invalid creation count')
                        active_corridors[origin] = record
                        seen_origins.add(origin)
                        if not restored:
                            created_origins.add(origin)
                        memory['restored' if restored else 'created'] += 1
                elif event == 'CORRIDOR_BLOCKED':
                    origin, direction, index, mask, count = (int(fields[k]) for k in ('origin','direction','index','mask','count'))
                    record = active_corridors.get(origin)
                    price = number(fields['pivot'])
                    if (not record or record[1] != direction or not 0 <= index < 17 or
                        not 0 < mask < 1<<17 or not mask & (1<<index) or count != len(active_corridors) or
                        fields['source'] != 'RAW_CROSS' or
                        not (record[3] <= price < record[4] if direction == 1 else record[4] < price <= record[3])):
                        raise ValueError('Invalid blocked structural crossing')
                    memory['blocked_raw_crosses'] += 1
                elif event == 'OPERATIONAL_STATE':
                    state, reason = fields['state'], fields['reason']
                    allowed = {
                        'FLAT': {'NO_BASKET'}, 'ACTIVE': {'ADDS_READY'},
                        'RECONCILING': {'DEAL_HISTORY', 'ENTRY_INTENT'},
                        'PAUSE_ADDS': {'ADD_GATE', 'CONFIG_MISMATCH', 'RISK_UNAVAILABLE'},
                        'RECOVERY_ONLY': {'FROZEN_PLAN'}, 'PROTECTION_ACTIVE': {'COMMITTED_STOP'},
                        'RISK_OVERRUN': {'BUDGET_EXCEEDED'}, 'CLOSING': {'CLOSE_IN_PROGRESS'},
                        'RECOVERY_REQUIRED': {'STORAGE', 'MEMORY', 'RECOVERY_PHASE', 'BROKER_PROTECTION', 'ENTRY_EVIDENCE'},
                    }
                    transition = (basket, state, reason)
                    if (schema != '5' or set(fields) != {'state', 'reason'} or basket < 0 or
                        (state == 'FLAT' and basket != 0) or reason not in allowed.get(state, ()) or
                        transition == last_operational or int(row['time_msc']) <= 0):
                        raise ValueError('Invalid operational state transition')
                    operational_states[state] += 1
                    last_operational = transition
                elif event == 'CLOSURE_ATTRIBUTION':
                    cause, detail = fields['cause'], fields['detail']
                    allowed = {
                        'VG_STRUCTURAL_OTHER': {'VERIFIED_NONSTRUCTURAL', 'NOT_NEGATIVE_OR_LEGACY'},
                        'VG_STRUCTURAL_SL': {'VERIFIED_HARD_SL'},
                        'VG_STRUCTURAL_INTENT': {'VERIFIED_HARD_CLOSE_RECEIPT', 'LEGACY_LINKED_HARD_CLOSE', 'LEGACY_RECOVERED_HARD_CLOSE'},
                        'VG_STRUCTURAL_UNKNOWN': {'NO_EXIT_EVIDENCE', 'INVALID_CLOSE_EVIDENCE', 'RECEIPT_CAPACITY_OR_CONFLICT',
                                                  'POSITION_HISTORY_UNAVAILABLE', 'DEAL_TYPE_UNAVAILABLE', 'DEAL_ENTRY_UNAVAILABLE',
                                                  'DEAL_ENTRY_UNSUPPORTED', 'DEAL_MEMBER_UNVERIFIED', 'DEAL_SYMBOL_UNVERIFIED',
                                                  'DEAL_VOLUME_UNAVAILABLE', 'DEAL_REASON_UNAVAILABLE', 'DEAL_TIME_UNAVAILABLE',
                                                  'DEAL_SL_UNAVAILABLE', 'DEAL_SIDE_UNVERIFIED', 'STOP_EVIDENCE_UNAVAILABLE',
                                                  'EXPERT_CLOSE_LINK_UNAVAILABLE', 'LEGACY_EXPERT_LINK_UNAVAILABLE', 'EXIT_REASON_UNCLASSIFIED'},
                    }
                    if (schema != '5' or basket <= 0 or detail not in allowed.get(cause, ()) or
                        not 0 <= int(fields['receipts']) <= 128):
                        raise ValueError('Invalid closure attribution diagnostic')
                    attribution_details[detail] += 1
                    attribution_latest[basket] = cause
                    attribution_unknown += int(cause == 'VG_STRUCTURAL_UNKNOWN')
                elif event == 'ADDITION_SIGNAL' and fields.get('policy') == 'ADAPTIVE_17':
                    if (fields['macro_relation'] not in ('VG_MACRO_ALIGNED','VG_MACRO_OPPOSITE') or
                        fields['regime'] != 'NORMAL' or fields['regime_allowed'] != '1' or fields['market_ready'] != '1'):
                        raise ValueError('Invalid adaptive addition signal')
                elif event == 'ADAPTIVE17_SEARCH':
                    finish_search()
                    expected, evaluated, pruned, unvisited, feasible, frontier = (int(fields[k]) for k in ('expected','evaluated','pruned','unvisited','feasible','frontier'))
                    complete = fields['complete']
                    if (min(expected, evaluated, pruned, unvisited, feasible, frontier) < 0 or
                        expected != evaluated + pruned + unvisited or frontier > feasible or feasible > evaluated or
                        complete not in ('0','1') or (complete == '1' and unvisited)):
                        issue('Invalid search accounting at row ' + str(rows))
                    scope = fields.get('scope')
                    if scope not in (None, 'FULL', 'BOOTSTRAP_SINGLETON') or (scope == 'BOOTSTRAP_SINGLETON' and (expected > 1 or (complete == '1' and expected != 1))):
                        issue('Invalid search scope at row ' + str(rows))
                    search = {'opportunity':fields['opportunity'], 'complete':complete == '1', 'frontier':frontier, 'masks':set(), 'scope':scope, 'feasible':feasible,
                              'sampled':None, 'sample':set(), 'incumbent':None, 'replay':set(), 'decision':False}
                    incomplete_searches += int(complete != '1')
                elif event == 'ADAPTIVE17_FRONTIER':
                    mask = int(fields['mask'])
                    if (not search or search['opportunity'] != fields['opportunity'] or mask in search['masks'] or mask <= 0 or
                        (search['scope'] == 'BOOTSTRAP_SINGLETON' and mask != 1)):
                        issue('Invalid frontier member at row ' + str(rows))
                    else:
                        for k in ('loss','peak_lots','rbr','nrd','nsc'):
                            if number(fields[k]) < 0:
                                raise ValueError('Negative geometry metric: ' + k)
                        if fields['ase'] != 'NA' and number(fields['ase']) < 0:
                            raise ValueError('Negative spacing metric')
                        search['masks'].add(mask)
                elif event == 'ECONOMIC_UNIVERSE':
                    sampled = int(fields['sampled'])
                    if (not economic_contract or not search or search['sampled'] is not None or basket != 0 or
                        fields['opportunity'] != search['opportunity'] or int(fields['complete']) != int(search['complete']) or
                        int(fields['feasible']) != search['feasible'] or int(fields['frontier']) != search['frontier'] or
                        len(search['masks']) != search['frontier'] or not 0 <= sampled <= min(10,search['feasible']) or
                        (not search['complete'] and sampled) or (search['complete'] and search['feasible'] and not sampled) or
                        fields['abstention'] != '1' or number(fields['local_net']) != 0 or
                        fields['rule'] != 'FIRST_CARDINALITY_MIN_EXCLUDED_INCUMBENT'):
                        raise ValueError('Invalid economic sample summary')
                    search['sampled'] = sampled
                elif event == 'ECONOMIC_CANDIDATE':
                    mask = int(fields['mask'])
                    if (not economic_contract or not search or search['sampled'] is None or basket != 0 or
                        fields['opportunity'] != search['opportunity'] or mask in search['sample'] or
                        len(search['sample']) >= search['sampled'] or not 0 < mask < 1<<17 or
                        selected_geometry(fields) is None or int(fields['entries']) > 8 or
                        int(fields['frontier']) != int(mask in search['masks']) or
                        int(fields['incumbent']) != int(not search['sample']) or
                        (not search['sample'] and mask not in search['masks']) or
                        (search['scope'] == 'BOOTSTRAP_SINGLETON' and mask != 1)):
                        raise ValueError('Invalid economic candidate identity')
                    if min(number(fields[k]) for k in ('loss','margin','rbr','nrd','nsc')) < 0 or min(number(fields[k]) for k in ('initial_volume','peak_lots','invalidation')) <= 0:
                        raise ValueError('Invalid economic candidate valuation')
                    if int(fields['entries']) == 1:
                        if fields['ase'] != 'NA':
                            raise ValueError('Singleton spacing must be unknown')
                    elif number(fields['ase']) < 0:
                        raise ValueError('Negative economic candidate spacing')
                    if not search['sample']:
                        search['incumbent'] = mask
                    search['sample'].add(mask)
                    economic_candidates += 1
                elif event == 'CONTEXTUAL_DECISION':
                    if (not decision_contract or not search or search['decision'] or basket != 0 or
                        fields['opportunity'] != search['opportunity'] or fields['status'] != 'NO_MODEL' or
                        fields['reason'] != ('REPLAY_PARITY_UNVERIFIED' if search['complete'] else 'INCOMPLETE_SEARCH') or
                        any(fields[k] != 'NA' for k in ('mask','model','utility')) or
                        (economic_contract and (search['sampled'] is None or len(search['sample']) != search['sampled']))):
                        raise ValueError('Unqualified contextual decision')
                    search['decision'] = True
                    contextual_decisions += 1
                elif event.startswith('GEOMETRY_REPLAY_'):
                    key = (fields['opportunity'], int(fields['mask']))
                    mask = key[1]
                    if not replay_contract or basket != 0:
                        raise ValueError('Replay outside Tester research contract')
                    if event == 'GEOMETRY_REPLAY_START':
                        start, horizon = int(fields['start_ms']), int(fields['horizon_ms'])
                        if (not search or key[0] != search['opportunity'] or mask not in search['sample'] or
                            mask in search['replay'] or len(search['sample']) != search['sampled'] or len(active_replays) > 32 or
                            fields['label_eligible'] != '0' or fields['assumption'] != 'OBSERVED_QUOTE' or
                            int(fields['incumbent']) != int(mask == search['incumbent']) or start <= 0 or horizon <= 0 or
                            not 0 < number(fields['limit']) <= number(fields['budget'])):
                            raise ValueError('Invalid geometry replay start')
                        search['replay'].add(mask)
                        active_replays[key] = dict(start=start, horizon=horizon, budget=number(fields['budget']),
                                                   filled=0, last=start, quality=fields['quality'])
                        replay_counts['started'] += 1
                    else:
                        r = active_replays[key]
                        if event == 'GEOMETRY_REPLAY_FILL':
                            level, time, filled = int(row['level']), int(fields['fill_ms']), int(fields['filled_mask'])
                            if not 1 <= level <= 17:
                                raise ValueError('Invalid replay fill level')
                            bit = 1 << (level-1)
                            if (fields['assumption'] != 'OBSERVED_QUOTE' or r['quality'] != 'VG_COST_KNOWN' or
                                not r['last'] <= time <= r['start']+r['horizon'] or not mask & bit or
                                bit <= r['filled'] or filled != r['filled'] | bit or
                                (not r['filled'] and (level != 1 or time != r['start'])) or
                                min(number(fields['price']),number(fields['volume'])) <= 0):
                                raise ValueError('Invalid replay fill')
                            r['last'], r['filled'] = time, filled
                        elif event in ('GEOMETRY_REPLAY_RESULT','GEOMETRY_REPLAY_CENSORED'):
                            last, recovery = int(fields['last_ms']), int(fields['recovery_ms'])
                            if (fields['label_eligible'] != '0' or int(fields['start_ms']) != r['start'] or
                                int(fields['horizon_ms']) != r['horizon'] or not r['last'] <= last <= r['start']+r['horizon'] or
                                (recovery and not r['start'] <= recovery <= last) or int(fields['filled_mask']) != r['filled']):
                                raise ValueError('Invalid geometry replay termination')
                            if event == 'GEOMETRY_REPLAY_RESULT':
                                if (not r['filled'] or r['quality'] != 'VG_COST_KNOWN' or number(fields['quote']) <= 0 or
                                    fields['reason'] not in ('INVALIDATION','MONETARY','PROTECTION','FALLBACK') or
                                    number(fields['net_est']) != number(fields['mark_est']) or
                                    abs(number(fields['net_est'])/r['budget']-number(fields['budget_r'])) > Decimal('0.0000001')):
                                    raise ValueError('Invalid unqualified replay outcome')
                                replay_counts['exited'] += 1
                            else:
                                if any(fields[k] != 'NA' for k in ('net_est','budget_r','quote')):
                                    raise ValueError('Censored replay cannot supply a reward')
                                replay_counts['censored'] += 1
                            del active_replays[key]
                        elif event not in ('GEOMETRY_REPLAY_LEVELS','GEOMETRY_REPLAY_PROTECTION'):
                            raise ValueError('Unknown geometry replay event')
                elif event == 'GEOMETRY_SELECTED':
                    selected[basket] = {k:fields[k] for k in ('mask','entries','depth') if k in fields}
                    if fields.get('effective') == 'ADAPTIVE_17':
                        if (not search or not search['complete'] or search['opportunity'] != fields['opportunity'] or
                            int(fields['mask']) not in search['masks'] or len(search['masks']) != search['frontier'] or
                            (economic_contract and (search['incumbent'] != int(fields['mask']) or len(search['sample']) != search['sampled']))):
                            issue('Selected mask outside complete frontier at row ' + str(rows))
                elif event == 'LADDER_SNAPSHOT':
                    unique = int(fields['unique'])
                    if not 0 <= unique <= 17 or fields['role'] not in ('current','frozen'):
                        raise ValueError('Invalid ladder summary')
                    snapshot = {'id':fields['snapshot'], 'role':fields['role'], 'unique':unique,
                                'slots':set(), 'prices':{}, 'aliases':{}, 'observed':defaultdict(int)}
                elif event == 'LADDER_LEVEL':
                    slot, index = int(row['level']), int(fields['index'])
                    if (not snapshot or fields['snapshot'] != snapshot['id'] or fields['role'] != snapshot['role'] or
                        not 0 <= slot < 17 or slot in snapshot['slots']):
                        raise ValueError('Orphan or duplicate semantic ladder slot')
                    snapshot['slots'].add(slot)
                    label = 'C' if slot == 8 else f'L{8-slot}' if slot < 8 else f'H{slot-8}'
                    if fields['label'] != label:
                        raise ValueError('Incorrect semantic ladder label')
                    if index == -1:
                        if fields['price'] != 'NA' or fields['aliases'] != 'NA':
                            raise ValueError('Invalid slot must not report a price')
                    else:
                        price, aliases = number(fields['price']), int(fields['aliases'])
                        if not 0 <= index < snapshot['unique'] or price <= 0 or not 0 < aliases < (1<<17):
                            raise ValueError('Invalid normalized ladder reference')
                        if index in snapshot['prices'] and (price != snapshot['prices'][index] or aliases != snapshot['aliases'][index]):
                            raise ValueError('Inconsistent aliased reference')
                        snapshot['prices'][index] = price
                        snapshot['aliases'][index] = aliases
                        snapshot['observed'][index] |= 1<<slot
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
                    kind, entries, filled = close_plan_metrics(fields, selected.get(basket))
                    plan_metrics[kind] += 1
                    plan_metrics['selected_entries'] += entries
                    plan_metrics['filled_entries'] += filled
                elif event == 'BASKET_CENSORED':
                    censored.add(basket)
            except (KeyError, ValueError, InvalidOperation, TypeError) as exc:
                issue(f'Invalid row {rows}: {exc}')
    except csv.Error as exc:
        issue(f'CSV parse failure: {exc}')
    finish_search()
    finish_snapshot()
    if active_replays:
        issue('Unterminated geometry replays')
    if pending_context is not None:
        issue('Missing opportunity context: ' + str(pending_context[0]))
    if restore_count is not None and len(active_corridors) != restore_count:
        issue('Incomplete structural memory restore')
    memory['active'] = len(active_corridors)
    if counts['RUN'] != 1 or counts['RUN_END'] != 1 or not end:
        issue('Missing or repeated RUN/RUN_END')
    for basket, net in closed.items():
        if basket in unknown or not deal_counts[basket] or abs(net-deals[basket]) > Decimal('0.000001'):
            issue(f'Unreconciled closed ledger: {basket}')
    if censored.intersection(closed):
        issue('Closed and censored identities overlap')
    return {'schema':schema, 'rows':rows, 'integrity_ok':not errors, 'errors':errors,
            'closed_baskets':len(closed), 'censored_baskets':len(censored),
            'closed_plan_metrics':plan_metrics, 'structural_memory':memory,
            'operational_states':dict(operational_states),
            'closure_attribution':{'details':dict(attribution_details), 'unresolved_events':attribution_unknown,
                                   'unresolved_baskets':sum(c == 'VG_STRUCTURAL_UNKNOWN' for c in attribution_latest.values())},
            'realized_net':str(sum(closed.values(), Decimal(0))) if not errors else None,
            'events':dict(counts), 'incomplete_searches':incomplete_searches, 'opportunity_contexts':contexts,
            'economic_candidates':economic_candidates, 'geometry_replay':replay_counts, 'contextual_decisions':contextual_decisions, 'equity_drawdown':None, 'economic_qualified':False}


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
