function e = statistic(variable, options)
%STATISTIC One entry of a quantity value's `statistics`: what is reported alongside the value.
%
%   E = did2.build.statistic(VARIABLE, 'Numeric', X, 'Unit', U, ...)   a number
%   E = did2.build.statistic(VARIABLE, 'Count', N)                     a count
%
%   Decided by Jess Haley, 2026-12-27 [a value carries its statistics],
%   did-schema docs/plans/did_v2_go_forward_class_audit.md: a quantity
%   value's `statistics` is "an open list of what is reported alongside the
%   value (standard deviation, standard error, range, confidence interval,
%   sample size, ...), each entry in the shared entry shape (variable = the
%   statistic's term; numeric or count; its own unit, checked like a
%   condition's), a series value's entry having one number per position."
%   Built in VH-Lab/DID-matlab#745.
%
%   VARIABLE is the statistic's term (did2.build.term, a {node, name} struct,
%   or a name): standard deviation STATO:0000237, standard error of the mean
%   STATO:0000037, range STATO:0000035, sample size STATO:0000088, ... (the
%   rows did-schema registers; the term registry is checked when the entry is
%   written into a cell, by did2.build.valueCell).
%
%   Exactly ONE value form:
%     'Numeric'        the statistic's canonical number(s), in 'Unit': one for
%                      a single value, one per position for a series value
%     'Count'          whole number(s) >= 0 (a sample size): no unit, never
%                      converted
%   With 'Numeric':
%     'Unit'           its canonical unit (a term); for a spread, the value's
%                      own canonical unit. Absent for a unitless statistic.
%     'SourceNumeric'  the number(s) as the source wrote them, one per number
%     'SourceUnit'     the unit the source gave them in (its registered term)
%     'Tolerance'      [minus plus] in 'Unit', for the whole entry
%   Either form:
%     'Approximate'    logical, for the whole entry
%     'Conditions'     what the statistic is qualified by: one entry, a struct
%                      array, or a cell of entries, each in the shared
%                      condition-entry shape of T6 (the shape a statement's
%                      `conditions` take: build each with did2.build.condition,
%                      join several with did2.build.list). A confidence limit's
%                      level is one: Decided by Jess Haley, 2026-12-29 [a
%                      confidence interval is two entries], did-schema
%                      docs/plans/did_v2_go_forward_class_audit.md: an
%                      interval is two entries, lower confidence limit
%                      (STATO:0000315) and upper confidence limit
%                      (STATO:0000314), and the interval's level (95%, ...) is
%                      a condition on each limit (VH-Lab/DID-matlab#770).
%                      Written as `conditions` on the entry; did2.build.valueCell
%                      writes it only where the LOADED schema declares
%                      `conditions` on the statistics entry, and refuses it
%                      elsewhere as any undeclared field (did2:build:unknownField),
%                      never dropping it. Each condition is checked there by
%                      did2.schema.statisticsProblems: a `variable`, exactly
%                      one value form, ONE value, a variable at most once.
%
%   The numbers are written as given: convert first with
%   did2.convert.toCanonical(..., 'Statistics', ...), which converts an entry
%   with a unit with the value (a standard deviation in mV goes to volts with
%   the same factor) and leaves a count as it is.
%
%   E is a struct, not yet checked against a schema: pass one, or a cell of
%   them (entries of different forms have different fields, so they do not
%   join into one struct array), to did2.build.valueCell as 'Statistics'. It
%   checks the entries (did2.schema.statisticsProblems) and that the loaded
%   schema declares `statistics` on the kind's cell.
%
%   Example:
%     sd = did2.build.statistic(did2.build.term('STATO:0000237', 'standard deviation'), ...
%         'Numeric', 0.002, 'Unit', did2.build.term('om:volt', 'volt'), ...
%         'SourceNumeric', 2, 'SourceUnit', did2.build.term('om:millivolt', 'millivolt'));
%     n = did2.build.statistic(did2.build.term('STATO:0000088', 'sample size'), 'Count', 12);
%     level = did2.build.condition(did2.build.term('STATO:0000561', 'confidence level'), ...
%         'Value', 0.95);
%     lo = did2.build.statistic(did2.build.term('STATO:0000315', 'lower confidence limit'), ...
%         'Numeric', 0.010, 'Unit', did2.build.term('om:volt', 'volt'), 'Conditions', level);
%     v = did2.build.valueCell('voltage', 0.012, 'SourceValue', 12, ...
%         'SourceUnit', did2.build.term('om:millivolt', 'millivolt'), ...
%         'Aggregate', did2.build.term('NCIT:C53319', 'Arithmetic Mean'), ...
%         'Statistics', {sd, n});
%
%   See also did2.build.valueCell, did2.build.condition, did2.build.list,
%   did2.convert.toCanonical, did2.schema.statisticsProblems.

arguments
    variable
    options.Numeric = []
    options.Count = []
    options.Unit = []
    options.SourceNumeric = []
    options.SourceUnit = []
    options.Approximate = []
    options.Tolerance = []
    options.Conditions = []
end
if isempty(variable) || iscell(variable) || (isstruct(variable) && ~isscalar(variable)) ...
        || (isstring(variable) && ~isscalar(variable))
    error('did2:build:typeMismatch', ...
        'statistic: the variable is one term: a name or a scalar {node, name} struct.');
end
hasNumeric = ~isempty(options.Numeric);
hasCount = ~isempty(options.Count);
if hasNumeric == hasCount
    error('did2:build:ruleViolated', ...
        'statistic: give exactly one of ''Numeric'' and ''Count''.');
end
e = struct('variable', {variable});
if hasCount
    for f = {'Unit', 'SourceNumeric', 'SourceUnit', 'Tolerance'}
        if ~isempty(options.(f{1}))
            error('did2:build:ruleViolated', ...
                'statistic: ''%s'' does not go with ''Count''; a count has no unit and no source number.', f{1});
        end
    end
    c = options.Count;
    if ~(isnumeric(c) && isreal(c) && all(isfinite(c(:))) && all(c(:) >= 0) ...
            && all(c(:) == round(c(:))))
        error('did2:build:typeMismatch', 'statistic: ''Count'' is whole numbers >= 0.');
    end
    e.count = reshape(double(c), 1, []);
else
    x = options.Numeric;
    if ~((isnumeric(x) || islogical(x)) && isreal(x))
        error('did2:build:typeMismatch', 'statistic: ''Numeric'' is real numbers.');
    end
    e.numeric = reshape(double(x), 1, []);
    if ~isempty(options.Unit); e.unit = options.Unit; end
    if ~isempty(options.SourceNumeric)
        s = options.SourceNumeric;
        if ~(isnumeric(s) && isreal(s)) || numel(s) ~= numel(x)
            error('did2:build:sizeMismatch', ...
                'statistic: ''SourceNumeric'' is one number per number of ''Numeric'' (%d).', numel(x));
        end
        e.source_numeric = reshape(double(s), 1, []);
    end
    if ~isempty(options.SourceUnit); e.source_unit = options.SourceUnit; end
    tol = options.Tolerance;
    if ~isempty(tol)
        if ~(isnumeric(tol) && numel(tol) == 2 && all(isfinite(tol(:))) && all(tol(:) >= 0))
            error('did2:build:badTolerance', ...
                'statistic: ''Tolerance'' is [minus plus], two non-negative finite numbers in ''Unit''.');
        end
        e.tolerance = struct('minus', double(tol(1)), 'plus', double(tol(2)));
    end
end
if ~isempty(options.Approximate)
    a = options.Approximate;
    if ~(isscalar(a) && (islogical(a) || (isnumeric(a) && (a == 0 || a == 1))))
        error('did2:build:typeMismatch', 'statistic: ''Approximate'' is one true/false.');
    end
    e.approximate = logical(a);
end
if ~isempty(options.Conditions)
    c = options.Conditions;
    if ~(isstruct(c) || (iscell(c) && all(cellfun(@(x) isstruct(x) && isscalar(x), c(:)))))
        error('did2:build:typeMismatch', ...
            ['statistic: ''Conditions'' is a condition entry (did2.build.condition), ' ...
             'a struct array of them, or a cell of them.']);
    end
    % one 1xN struct array, as a statement's conditions (did2.build.list)
    e.conditions = did2.build.list(c);
end
end
