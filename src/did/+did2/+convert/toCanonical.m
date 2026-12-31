function [canonicalValue, canonicalUnit, conversion] = toCanonical(value, sourceUnit, valueKind, options)
%TOCANONICAL A number in a source unit, converted to its canonical unit through the term registry.
%
%   [CANONICALVALUE, CANONICALUNIT, CONVERSION] = did2.convert.toCanonical(VALUE,
%   SOURCEUNIT, VALUEKIND) is the one unit conversion of v2 (did-schema #602;
%   Jess Haley, 2026-12-21 [units convert through the registry]: "one
%   conversion function in DID-matlab reads the term registry's
%   canonical_unit and factor; the v2 writer and the migrators convert
%   through it, keeping the source value and unit"). Nothing else holds a
%   conversion factor: each factor is the term registry row's `factor`, and
%   each canonical unit its `canonical_unit` (did-schema
%   schemas/registry/did_v2_term_registry.json; [one shape for measured
%   numbers], Jess Haley, 2026-11-17: "each unit's registry row gains
%   canonical_unit and factor").
%
%   VALUE       a numeric array (any size; NaN stays NaN), or [] to ask only
%               for the factor and the canonical unit.
%   SOURCEUNIT  the unit VALUE is in: a term {node, name} or text. A node is
%               looked up by node; with no node, the name is looked up as a
%               registered name, then as a registered synonym (spacing and
%               case ignored, as did2.schema.termIndex). A spelling the
%               registry does not hold ('mV') is not guessed: the caller maps
%               it to its registered term first.
%   VALUEKIND   the value kind the number is (a value class: 'voltage',
%               'time', 'concentration', 'humidity', ...), whose canonical
%               field(s) and unit(s) its class's top-level `canonical` list
%               declares; or such a list given directly, a struct array
%               {field, unit} (for a cell whose canonical slots are not a
%               value class's, e.g. dose.amount_per_body_mass); or '' for no
%               kind: the unit's own canonical unit, with no field.
%
%   CANONICALVALUE  VALUE * factor + offset ([] when VALUE is []).
%   CANONICALUNIT   the registered canonical unit, a term {node, name}.
%   CONVERSION      a struct: field (the canonical field of VALUEKIND the
%                   value goes in; '' with no kind), factor, offset (0
%                   unless the unit's row gives one; [] on a refusal, as
%                   factor), source_value (VALUE, unchanged), source_unit
%                   (SOURCEUNIT as its registered term) and reason (''
%                   when converted). A caller that multiplies by factor
%                   itself must also add offset.
%
%   THE RULE, in order:
%     1. A source unit that IS one of the kind's canonical units converts with
%        factor 1 into that field (a canonical unit is its own, factor 1).
%     2. PERCENT (om:percent) converts to a fraction, factor 0.01, except
%        where the kind's canonical unit is itself percent (rule 1: humidity's
%        percent_relative_humidity stays percent) ([units convert through the
%        registry]). A registry row holds one canonical_unit and percent's is
%        itself (humidity's canonical unit; did-schema tools/check_term_registry.py
%        R16 requires that), so this one exception is the function's, not a
%        row's (did-schema #602). The fraction is the canonical unit of the
%        `fraction` value kind, read from that class.
%     3. Otherwise the registry row's canonical_unit and factor, when the
%        canonical unit is one of the kind's canonical units, and its
%        offset: canonical = factor * value + offset. A row with no `offset`
%        column has offset 0. Only a unit whose zero is not its canonical
%        unit's zero has one: kelvin (factor 1, offset -273.15) and degree
%        Fahrenheit (factor 5/9, offset -160/9) to degree Celsius
%        ([common units are registered], Jess Haley, 2026-12-27: "kelvin and
%        [degree Fahrenheit] need an offset rule so DID-matlab
%        `did2.convert.toCanonical` converts temperature, and the converter
%        lands first"; VH-Lab/DID-matlab#743, Waltham-Data-Science/did-schema#659).
%        Rules 1 and 2 have offset 0.
%
%   REFUSALS. A unit the registry does not hold ('did2:convert:toCanonical:unknownUnit'),
%   a registered unit whose row records no conversion (canonical_unit false:
%   pixel, frame, ...; 'did2:convert:toCanonical:unconvertible'), a unit whose
%   canonical unit is not one of the kind's ('did2:convert:toCanonical:wrongKind'),
%   a kind that declares no canonical list ('did2:convert:toCanonical:noCanonical'),
%   a unit given by a name several registered terms share
%   ('did2:convert:toCanonical:ambiguousUnit': the message names each node;
%   [one name per term, per value list], Jess Haley, 2026-12-31)
%   and a schema with no term registry ('did2:convert:toCanonical:noRegistry')
%   are errors whose message says why. Nothing is guessed.
%   With 'OnRefusal', 'empty' a refusal is not an error: CANONICALVALUE and
%   CANONICALUNIT are [], CONVERSION.factor is [], CONVERSION.reason says
%   why and CONVERSION.identifier gives the error identifier above.
%
%   STATISTICS ([a value carries its statistics], Decided by Jess Haley,
%   2026-12-27, did-schema did_v2_go_forward_class_audit.md;
%   VH-Lab/DID-matlab#745). With 'Statistics', ENTRIES (a statistics entry,
%   a struct array or a cell of them: did2.build.statistic's fields, the
%   number as the source wrote it in `source_numeric`, its unit in
%   `source_unit`) CONVERSION also holds:
%     statistics          a 1xN cell, each entry converted:
%                         - a `count` (a sample size) is a count: it is not
%                           converted and carries no unit;
%                         - an entry with a `source_numeric` and a
%                           `source_unit` converts by the rule above, for
%                           VALUEKIND, so a statistic in the value's unit
%                           converts with the value's factor (a standard
%                           deviation in mV goes to volts, x0.001); its
%                           `numeric` and `unit` are written, and its
%                           `source_unit` becomes the registered term. A unit
%                           that is registered and converts, but not to one
%                           of VALUEKIND's canonical units, converts to its
%                           own canonical unit (the entry's unit is its own);
%                         - an entry whose unit converts with an OFFSET
%                           (kelvin, degree Fahrenheit) is refused
%                           ('did2:convert:toCanonical:offsetStatistic'): a
%                           spread (a standard deviation, a standard error)
%                           converts with the factor alone, a level (a
%                           range's ends) with the offset too, and the entry
%                           does not say which it is. Nothing is guessed;
%                         - an entry with a `source_numeric` and no unit is
%                           a unitless statistic: `numeric` is the number as
%                           written, with no `unit`;
%                         - an entry that already gives `numeric` (and no
%                           source number) is kept as given.
%                         A `tolerance` is kept as given (it is in `unit`).
%     statistics_reasons  a 1xN cellstr, '' for each entry converted or kept,
%                         else why it was not (an entry left with no
%                         `numeric`, its source kept).
%   A refused entry is an error with the identifier of the refusal above,
%   unless 'OnRefusal' is 'empty'. The value's own refusal does not stop the
%   entries: each is converted (or refused) on its own unit.
%
%   Example:
%     [v, u, c] = did2.convert.toCanonical(250, ...
%         did2.build.term('om:millisecond-Time', 'millisecond'), 'time');
%     % v = 0.25, u = {om:second-Time, second}, c.field = 'seconds',
%     % c.source_value = 250, c.source_unit = the millisecond term
%
%   See also did2.schema.termIndex, did2.schema.classCanonical.

arguments
    value {mustBeNumericOrLogical}
    sourceUnit
    valueKind = ''
    options.OnRefusal {mustBeMember(options.OnRefusal, {'error', 'empty'})} = 'error'
    options.Statistics = []
end

[canonicalValue, canonicalUnit, conversion] = convertValue(value, sourceUnit, valueKind, options);
if ~isempty(options.Statistics)
    [conversion.statistics, conversion.statistics_reasons] = convertStatistics( ...
        options.Statistics, valueKind, options);
end
end

function [canonicalValue, canonicalUnit, conversion] = convertValue(value, sourceUnit, valueKind, options)
% the value's conversion (THE RULE in the header)

canonicalValue = [];
canonicalUnit = [];
conversion = struct('field', '', 'factor', [], 'offset', [], 'source_value', value, ...
    'source_unit', [], 'reason', '', 'identifier', '');

ix = did2.schema.termIndex();
if ~isstruct(ix) || ~isfield(ix, 'present') || ~ix.present
    [conversion] = refuse(conversion, options, 'noRegistry', ...
        'the schema in use has no term registry, so no unit can be converted');
    return;
end

% ---- the source unit's registry row ----------------------------------------
[row, given, ambiguous] = registryRow(ix, sourceUnit);
if ~isempty(ambiguous)
    conversion = refuse(conversion, options, 'ambiguousUnit', ambiguous);
    return;
end
if isempty(row)
    conversion = refuse(conversion, options, 'unknownUnit', ...
        sprintf('unit %s is not in the term registry', given));
    return;
end
conversion.source_unit = struct('node', row.node, 'name', row.name);

% ---- the kind's canonical field(s) and unit(s) ------------------------------
[canon, kindText] = kindCanonical(valueKind);
if isempty(canon) && ~isEmptyKind(valueKind)
    conversion = refuse(conversion, options, 'noCanonical', ...
        sprintf('value kind %s declares no canonical field and unit', kindText));
    return;
end

% rule 1: the source unit is one of the kind's canonical units
hit = canonIndex(canon, row.node);
if ~isempty(hit)
    [canonicalValue, canonicalUnit, conversion] = converted(value, 1, 0, ...
        canon(hit).unit, canon(hit).field, conversion);
    return;
end

% rule 2: percent is a fraction x0.01 unless the kind's canonical unit is percent
if sameNode(row.node, 'om:percent')
    fr = kindCanonical('fraction');
    if isempty(fr)
        conversion = refuse(conversion, options, 'noCanonical', ...
            'value kind fraction declares no canonical unit, so a percent cannot be converted to it');
        return;
    end
    target = fr(1).unit;
    field = '';
    if ~isEmptyKind(valueKind)
        hit = canonIndex(canon, target.node);
        if isempty(hit)
            conversion = refuse(conversion, options, 'wrongKind', sprintf( ...
                'a percent converts to a fraction (%s), which is not a canonical unit of value kind %s', ...
                target.node, kindText));
            return;
        end
        field = canon(hit).field;
        target = canon(hit).unit;
    end
    [canonicalValue, canonicalUnit, conversion] = converted(value, 0.01, 0, target, field, conversion);
    return;
end

% rule 3: the registry row's canonical unit, factor and offset
offset = rowOffset(row);
if isempty(row.canonical_unit) || isempty(row.factor)
    conversion = refuse(conversion, options, 'unconvertible', sprintf( ...
        'the term registry records no conversion for unit %s (%s): its canonical_unit and factor are false', ...
        row.node, row.name));
    return;
end
if isEmptyKind(valueKind)
    [canonicalValue, canonicalUnit, conversion] = converted(value, row.factor, offset, ...
        row.canonical_unit, '', conversion);
    return;
end
hit = canonIndex(canon, row.canonical_unit.node);
if isempty(hit)
    conversion = refuse(conversion, options, 'wrongKind', sprintf( ...
        'unit %s (%s) converts to %s (%s), which is not a canonical unit of value kind %s', ...
        row.node, row.name, row.canonical_unit.node, row.canonical_unit.name, kindText));
    return;
end
[canonicalValue, canonicalUnit, conversion] = converted(value, row.factor, offset, ...
    canon(hit).unit, canon(hit).field, conversion);
end

% ===================== statistics ==========================================

function [out, reasons] = convertStatistics(entries, valueKind, options)
% each statistics entry converted on its own unit (see STATISTICS above)
if isstruct(entries)
    entries = num2cell(reshape(entries, 1, []));
elseif ~iscell(entries)
    error('did2:convert:toCanonical:badStatistics', ...
        'toCanonical: ''Statistics'' is an entry (a struct), a struct array or a cell of them.');
end
entries = reshape(entries, 1, []);
out = entries;
reasons = repmat({''}, 1, numel(entries));
for k = 1:numel(entries)
    e = entries{k};
    if ~isstruct(e) || ~isscalar(e)
        error('did2:convert:toCanonical:badStatistics', ...
            'toCanonical: statistic %d is not one struct (%s).', k, class(e));
    end
    if given(e, 'count')
        continue;   % a count is a count: never converted, no unit
    end
    if ~given(e, 'source_numeric')
        if ~given(e, 'numeric')
            reasons{k} = 'the entry gives no number (no numeric, source_numeric or count)';
        end
        continue;   % already canonical: kept as given
    end
    src = e.source_numeric;
    if ~(isnumeric(src) || islogical(src))
        reasons{k} = 'its source_numeric is not a number';
        if strcmp(options.OnRefusal, 'error')
            error('did2:convert:toCanonical:badStatistics', 'toCanonical: statistic %d: %s.', k, reasons{k});
        end
        continue;
    end
    if ~given(e, 'source_unit')
        % a unitless statistic: the number as written, no unit
        e.numeric = double(src);
        out{k} = e;
        continue;
    end
    quiet = options;
    quiet.OnRefusal = 'empty';
    [v, u, c] = convertValue(src, e.source_unit, valueKind, quiet);
    if isempty(c.factor) && strcmp(c.identifier, 'did2:convert:toCanonical:wrongKind')
        % registered and convertible, but not to the value kind's unit: the
        % entry's unit is its own
        [v, u, c] = convertValue(src, e.source_unit, '', quiet);
    end
    if ~isempty(c.factor) && ~isempty(c.offset) && c.offset ~= 0
        % a unit with an offset: a spread takes the factor alone, a level
        % the offset too, and the entry does not say which (see STATISTICS)
        c.reason = sprintf(['its unit %s converts with an offset (%g), and a statistic ' ...
            'does not say whether it is a spread (factor only) or a level (factor and ' ...
            'offset); give its numeric in the canonical unit'], ...
            termText(c.source_unit), c.offset);
        c.identifier = 'did2:convert:toCanonical:offsetStatistic';
        c.factor = [];
    end
    if isempty(c.factor)
        reasons{k} = c.reason;
        if strcmp(options.OnRefusal, 'error')
            error(c.identifier, 'toCanonical: statistic %d: %s.', k, c.reason);
        end
        continue;
    end
    e.numeric = v;
    e.unit = u;
    e.source_unit = c.source_unit;
    out{k} = e;
end
end

function tf = given(e, name)
% E gives NAME (an absent JSON key decodes as [])
tf = isfield(e, name) && ~isempty(e.(name)) ...
    && ~(isstruct(e.(name)) && isscalar(e.(name)) && isempty(fieldnames(e.(name))));
end

% ===================== helpers =============================================

function [v, u, conversion] = converted(value, factor, offset, unit, field, conversion)
% the converted value (factor, then offset), its canonical unit, and the
% record of the conversion
if isempty(value)
    v = [];
else
    v = double(value) * factor + offset;
end
u = struct('node', char(unit.node), 'name', char(unit.name));
conversion.field = char(field);
conversion.factor = factor;
conversion.offset = offset;
end

function x = rowOffset(row)
% the registry row's offset (did2.schema.termIndex): 0 when the index
% predates the column or the row gives none
x = 0;
if isfield(row, 'offset') && isnumeric(row.offset) && isscalar(row.offset) ...
        && isfinite(row.offset)
    x = double(row.offset);
end
end

function s = termText(t)
% a registered term as text, for a message
s = '(none)';
if isstruct(t) && isscalar(t) && isfield(t, 'node')
    s = sprintf('%s (%s)', char(t.node), char(t.name));
end
end

function conversion = refuse(conversion, options, id, why)
% a refusal: an error, or (OnRefusal 'empty') the reason in CONVERSION
identifier = ['did2:convert:toCanonical:' id];
if strcmp(options.OnRefusal, 'error')
    error(identifier, 'toCanonical: %s.', why);
end
conversion.reason = why;
conversion.identifier = identifier;
conversion.factor = [];
conversion.offset = [];
end

function [row, given, ambiguous] = registryRow(ix, unit)
% the registered row SOURCEUNIT names: by node, else by name, else by synonym.
% AMBIGUOUS is '' or, for a name several registered terms share, the refusal
% text naming each by its node (did2.schema.ambiguousTermNameText)
row = [];
ambiguous = '';
node = '';
name = '';
if isstruct(unit) && isscalar(unit)
    if isfield(unit, 'node') && ~isempty(unit.node); node = strtrim(char(unit.node)); end
    if isfield(unit, 'name') && ~isempty(unit.name); name = strtrim(char(unit.name)); end
elseif ischar(unit) || (isstring(unit) && isscalar(unit))
    name = strtrim(char(unit));
end
if ~isempty(node)
    given = sprintf('"%s"', node);
    key = did2.schema.curieKey(node);
    if isKey(ix.byNode, key)
        row = ix.byNode(key);
    end
    return;
end
given = sprintf('"%s"', name);
if isempty(name)
    given = '(none given)';
    return;
end
key = did2.schema.termNameKey(name);
if isKey(ix.byName, key)
    [row, rows] = did2.schema.termByName(ix, name, {}, 'OnAmbiguous', 'empty');
    if isempty(row)
        ambiguous = did2.schema.ambiguousTermNameText(name, rows);
    end
elseif isfield(ix, 'bySynonym') && isKey(ix.bySynonym, key)
    row = ix.bySynonym(key);
end
end

function [canon, kindText] = kindCanonical(valueKind)
% the kind's canonical rows as a 1xN struct array {field, unit{node, name}}
canon = struct('field', {}, 'unit', {});
kindText = '(none)';
if isstruct(valueKind)
    kindText = '(given list)';
    rows = num2cell(reshape(valueKind, 1, []));
else
    if isEmptyKind(valueKind)
        return;
    end
    kindText = char(valueKind);
    try
        c = did2.schema.cache.shared();
        if ~c.hasClass(kindText)
            return;
        end
        s = c.getClass(kindText);
    catch
        return;
    end
    if ~isstruct(s) || ~isfield(s, 'canonical') || isempty(s.canonical)
        return;
    end
    rows = s.canonical;
    if isstruct(rows)
        rows = num2cell(reshape(rows, 1, []));
    end
end
for k = 1:numel(rows)
    r = rows{k};
    if isstruct(r) && isfield(r, 'field') && isfield(r, 'unit') && isstruct(r.unit) ...
            && isfield(r.unit, 'node') && ~isempty(r.unit.node)
        nm = '';
        if isfield(r.unit, 'name'); nm = char(r.unit.name); end
        canon(end+1) = struct('field', char(r.field), ...
            'unit', struct('node', char(r.unit.node), 'name', nm)); %#ok<AGROW>
    end
end
end

function tf = isEmptyKind(valueKind)
tf = ~isstruct(valueKind) && (isempty(valueKind) || ...
    ((ischar(valueKind) || isstring(valueKind)) && isempty(strtrim(char(valueKind)))));
end

function hit = canonIndex(canon, node)
hit = [];
for k = 1:numel(canon)
    if sameNode(canon(k).unit.node, node)
        hit = k;
        return;
    end
end
end

function tf = sameNode(a, b)
tf = strcmp(did2.schema.curieKey(char(a)), did2.schema.curieKey(char(b)));
end
