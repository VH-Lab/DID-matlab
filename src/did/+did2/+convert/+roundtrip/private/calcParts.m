function [v1, leaf, inputs, spec, absLeaf] = calcParts(bodies, leafClass, v1Class, methodName, opts)
%CALCPARTS The parts every tuning calculation inverse shares: the converted
%   calculation, its v1 identity, its `app` block and its method parameters.
%
%   [V1, LEAF, INPUTS, SPEC] = calcParts(BODIES, LEAFCLASS, V1CLASS, METHODNAME)
%   reads what did2.convert.migrators_j.private.jCalculation emitted for one
%   v1 calculator document (BODIES): the named calculation LEAFCLASS, its
%   session anchor, and the `software` entities (with their version
%   assertions) for the calculator, the operating system and the interpreter.
%
%   V1 holds, in NDI's v1 shape (calculator.json + app.json + base.json at the
%   locked NDI-matlab `main`, 3cb19a8):
%     document_class.class_name   V1CLASS (the v1 spelling)
%     base.id, session_id, datestamp   the calculation (rebuildBase); base.name
%                                 is '' (v2 never writes it; #73 item 54)
%     app.name, version, url      the `software_id` entity: its name, its
%                                 version assertion, its global_identifier;
%                                 for a component "part of" its program
%                                 (softwareProgram), the component's v1
%                                 name and the program's version and url
%     app.os, os_version          the `operating_system_id` entity
%     app.interpreter, interpreter_version   the `interpreter_id` entity
%     <V1CLASS>.input_parameters  method.parameters, read back by
%                                 methodParameters
%   An `app` block is written only when the calculation names software; a
%   software entity named METHODNAME with no version and no url is the one
%   jCalculation mints when the v1 `app` block names none, and writes no app.
%
%   LEAF is the calculation (a struct; [] when none was emitted, and SPEC says
%   so). INPUTS are its `input_id` edges, in order; the caller names them (the
%   v1 edge names are not kept, only their order: jCalculation inputIds).
%   SPEC.equivalents states the calculator block's inner `depends_on` copy:
%   jCalculation leaves it unwritten only when every entry restates the
%   top-level edge of the same name ([restated values checked], Jess Haley,
%   2026-10-26), so each entry can only have been one of the top-level edges;
%   the caller adds those once it has named them (innerDependsOn).
%   SPEC.unplaced names every emitted document with no role here.
%
%   OPTS.Tuning (the tuning families; Jess Haley, 2026-10-27, did-schema
%   V_eta_go_forward_class_audit.md):
%     - [absolute-value fits are a second calculation] (2026-10-27;
%       superseded 2026-10-28 by [absolute-value fits are fit entries], and
%       no longer written by the migrator): a second LEAFCLASS document
%       whose method parameters hold {'response transform', 'absolute
%       value'} is the `abs` block's calculation: returned as ABSLEAF ([]
%       when none), and LEAF is the other one. Kept so a batch migrated
%       before reads back;
%     - [tuning fits use curve fitting now]: the method parameters
%       'function' and 'response transform' are the v2 method's own (the
%       fits' models; the transform), not v1 settings, and are not rebuilt.
%       Since [fit model stated once] (Jess Haley, 2026-10-29, did-schema
%       V_eta_go_forward_class_audit.md) the migrator writes no 'function'
%       parameter (each fit's model_fit entry names its model, and
%       fitBlocks rebuilds v1 from those); 'function' is still skipped here
%       so a document migrated before then reads back the same;
%     - [tuning best value is a condition] (2026-10-28): a parameter
%       '<V2 stimulus variable> selection' = 'best' is the rule of a
%       tuningcurve_calc `best` selection, whose v1 form stays in the
%       `selection` setting: not rebuilt here (tuningInverse reads it).
%       Since [tuning selection rule stated once] (Jess Haley, 2026-11-09)
%       the migrator no longer writes it; skipped so a batch migrated
%       before reads back the same;
%     - [parameter names map by table]: the other parameters are named back
%       through did2.convert.tuningNames (methodParameters(..., true)).

arguments
    bodies
    leafClass
    v1Class
    methodName
    opts.Tuning (1,1) logical = false
    opts.Table = []    % name the settings through the table (default: OPTS.Tuning)
    opts.ParameterNames = {}   % n x 2 {v1 path, v2 name} (jCalculation's option)
end
if isempty(opts.Table)
    opts.Table = opts.Tuning;
end
spec = emptySpec();
v1 = struct();
leaf = [];
absLeaf = [];
inputs = {};
n = numel(bodies);
used = false(1, n);
for k = 1:n
    if ~strcmp(classNameOf(bodies{k}), leafClass)
        continue;
    end
    if opts.Tuning && isAbsoluteValueCalculation(bodies{k})
        if isempty(absLeaf)
            absLeaf = bodies{k};
            used(k) = true;
        end
    elseif isempty(leaf)
        leaf = bodies{k};
        used(k) = true;
    end
end
if isempty(leaf)
    spec.unplaced{end+1} = sprintf('no %s was emitted', leafClass);
    return;
end
base = rebuildBase(leaf);
inputs = edgeIds(leaf, 'input_id');
anchors = edgeIds(leaf, 'time_reference_id');
roles = {'software_id', 'operating_system_id', 'interpreter_id'};
roleIds = cell(1, numel(roles));
for r = 1:numel(roles)
    roleIds{r} = edgeIds(leaf, roles{r});
end
ents = repmat(struct('name', '', 'version', '', 'url', '', 'found', false), 1, numel(roles));
for k = 1:n
    if used(k); continue; end
    b = bodies{k};
    id = char(getIn(did2.document.blockOf(b, 'base'), 'id'));
    switch classNameOf(b)
        case 'relative_time_reference'
            if any(strcmp(id, anchors))
                used(k) = true;
            elseif isSessionTime(b, base.session_id)
                % the session's time pass 1 gave the calculation
                % (jCalculation, jSessionAnchor), which
                % did2.convert.resolveCalculationTimes re-points at its
                % inputs' epoch (Decided by Jess Haley, 2026-12-27 [a
                % calculation's time is its data's extent], did-schema
                % did_v2_go_forward_class_audit.md); the session's time
                % stays in the batch (other documents name it) and holds
                % nothing of the v1 calculator but its session
                used(k) = true;
            end
        case 'entity'
            for r = 1:numel(roles)
                if any(strcmp(id, roleIds{r})) && ~ents(r).found
                    ents(r).found = true;
                    ents(r).name = fieldText(did2.document.blockOf(b, 'entity'), 'name');
                    g = getRenamed(did2.document.blockOf(b, 'entity'), 'global_identifier');
                    if iscell(g) && ~isempty(g); g = g{1}; end
                    if ischar(g) || (isstring(g) && isscalar(g))
                        ents(r).url = char(g);
                    end
                    used(k) = true;
                    break;
                end
            end
    end
end
for k = 1:n
    if used(k) || ~strcmp(classNameOf(bodies{k}), 'assertion'); continue; end
    b = bodies{k};
    [~, variable] = termParts(getIn(did2.document.blockOf(b, 'statement'), 'variable'));
    if ~strcmpi(variable, 'version number'); continue; end
    owner = edgeIds(b, 'entity_id');
    for r = 1:numel(roles)
        if ents(r).found && isscalar(owner) && any(strcmp(owner{1}, roleIds{r})) ...
                && isempty(ents(r).version)
            ents(r).version = char(getIn(kindCellOf(b, 'text'), 'text'));
            used(k) = true;
            break;
        end
    end
end
if ents(1).found && isscalar(roleIds{1}) && isempty(ents(1).version) && isempty(ents(1).url)
    % [software components are named as their repo calls them] (Decided by
    % Jess Haley, 2026-12-11): the component's program carries the version
    % and the url; v1's name is the component's v1 spelling
    [nm, ver, url, used, isPart] = softwareProgram(bodies, used, roleIds{1}{1}, ents(1).name);
    if isPart
        ents(1).name = nm;
        ents(1).version = ver;
        ents(1).url = url;
    end
end
for k = find(~used)
    spec.unplaced{end+1} = sprintf('emitted document %d (%s) has no role in a %s', ...
        k, classNameOf(bodies{k}), v1Class);
end

v1.document_class = struct('class_name', v1Class);
v1.base = struct('id', base.id, 'session_id', base.session_id, 'name', '', ...
    'datestamp', base.datestamp);
minted = ents(1).found && strcmp(ents(1).name, methodName) ...
    && isempty(ents(1).version) && isempty(ents(1).url);
if any([ents.found]) && ~(minted && ~ents(2).found && ~ents(3).found)
    app = struct('name', '', 'version', '', 'url', '', 'os', '', 'os_version', '', ...
        'interpreter', '', 'interpreter_version', '');
    if ents(1).found && ~minted
        app.name = ents(1).name;
        app.version = ents(1).version;
        app.url = ents(1).url;
    end
    app.os = ents(2).name;
    app.os_version = ents(2).version;
    app.interpreter = ents(3).name;
    app.interpreter_version = ents(3).version;
    v1.app = app;
end
entries = getIn(did2.document.blockOf(leaf, 'interaction'), 'method', 'parameters');
if opts.Tuning
    entries = withoutFitParameters(entries);
end
[params, bad] = methodParameters(entries, logical(opts.Table), opts.ParameterNames);
spec.unplaced = [spec.unplaced, bad];
blk = struct();
if ~isempty(fieldnames(params))
    blk.input_parameters = params;
end
v1.(v1Class) = blk;
end

function tf = isAbsoluteValueCalculation(b)
%ISABSOLUTEVALUECALCULATION A calculation whose method says the response was
%   transformed to its absolute value ([absolute-value fits are a second
%   calculation]).
tf = false;
entries = asCell(getIn(did2.document.blockOf(b, 'interaction'), 'method', 'parameters'));
for k = 1:numel(entries)
    [~, name] = termParts(getIn(entries{k}, 'variable'));
    if strcmp(name, 'response transform') && strcmp(char(getIn(entries{k}, 'text')), 'absolute value')
        tf = true;
        return;
    end
end
end

function out = withoutFitParameters(entries)
%WITHOUTFITPARAMETERS The method parameters less the v2 method's own
%   ('function', 'response transform', and a best selection's rule '<v2
%   stimulus variable> selection' = 'best').
c = asCell(entries);
keep = true(1, numel(c));
for k = 1:numel(c)
    [~, name] = termParts(getIn(c{k}, 'variable'));
    keep(k) = ~any(strcmp(name, {'function', 'response transform'})) ...
        && ~isBestRule(c{k}, name);
end
out = c(keep);
end

function tf = isBestRule(entry, name)
%ISBESTRULE A '<V2 stimulus variable> selection' = 'best' parameter ([tuning
%   best value is a condition], Jess Haley, 2026-10-28).
tf = false;
t = regexp(name, '^(.+) selection$', 'tokens', 'once');
if isempty(t) || ~strcmp(char(getIn(entry, 'text')), 'best')
    return;
end
[~, tf] = did2.convert.tuningNames('v1', t{1});
end
