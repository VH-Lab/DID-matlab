function checkMethodSharedAndOwn(statement, method, docs)
%CHECKMETHODSHAREDANDOWN An inline method beside `method_id` only adds settings.
%
%   did2.build.checkMethodSharedAndOwn(STATEMENT, METHOD) raises
%   did2:build:ruleViolated unless
%     * STATEMENT's `method_id` edge names METHOD (its base.id),
%     * STATEMENT's inline `method.term`, if it has an inline method, is empty,
%       and
%     * no variable of STATEMENT's inline `method.parameters` is also a
%       variable of METHOD's `parameters` (compared by node, else by label).
%   This is the did-schema interaction rule `method_shared_and_own` (Jess Haley
%   2026-10-22 [method shared plus own], [rules and clock_alignment tenet]): a
%   statement with `method_id` may also carry an inline `method` whose
%   parameters add settings only this run had. A CHANGED shared setting is a
%   variant method document with `parent_id`, not an inline override.
%   did2.build checks the term half when it builds the statement; the variable
%   half needs the shared method document, so a caller that holds both (a
%   migrator, an import) calls this. STATEMENT and METHOD are built document
%   structs (did2.build.*) or did2.document objects.
%
%   did2.build.checkMethodSharedAndOwn(STATEMENT, PIPELINE, DOCS) is the same
%   check when `method_id` names a method PIPELINE, an `entity` of type Group
%   whose steps are `method` documents `member of` it ([multi-step methods
%   are pipelines], Decided by Jess Haley, 2026-12-01, did-schema
%   did_v2_go_forward_class_audit.md: "an interaction's `method_id` may name
%   the pipeline"): the shared settings are every step's, read from DOCS (the
%   steps and their `member of` relations; other documents are ignored), and
%   the steps themselves are checked with did2.build.checkPipelineMembers.
%   A Group with no method step in DOCS is not a method: did2:build:badOption.
%
%   See also did2.build.method, did2.build.statement, did2.build.checkDoseIngredients,
%            did2.build.checkPipelineMembers.

arguments
    statement
    method
    docs = {}
end

statement = asStruct(statement);
method = asStruct(method);
mid = did2.document.idOf(method);
named = edgeIds(statement, 'method_id');
if ~isequal(named, {mid})
    error('did2:build:ruleViolated', ...
        ['method_shared_and_own (statement %s): its method_id names %s, not the ' ...
         'method given (%s).'], did2.document.idOf(statement), strjoin(named, ', '), mid);
end
inline = [];
if isFlatDoc(statement)
    % a flat statement: its inline method is its top-level `method`
    if isfield(statement, 'method') && isstruct(statement.method) ...
            && isscalar(statement.method)
        inline = statement.method;
    end
else
    for b = reshape(fieldnames(statement), 1, [])
        blk = statement.(b{1});
        if isstruct(blk) && isscalar(blk) && isfield(blk, 'method') && isstruct(blk.method) ...
                && isscalar(blk.method)
            inline = blk.method;
            break;
        end
    end
end
if isempty(inline)
    return;
end
if isfield(inline, 'term') && ~blankTerm(inline.term)
    error('did2:build:ruleViolated', ...
        ['method_shared_and_own (statement %s): beside method_id %s the inline ' ...
         'method only adds settings; its term must be empty.'], did2.document.idOf(statement), mid);
end
own = variableKeys(inline);
shared = {};
mb = blockView(method, 'method');   % a method document's own fields, either layout
if isstruct(mb)
    shared = variableKeys(mb);
end
if isGroupEntity(method)
    shared = pipelineVariables(method, docs);
end
both = intersect(own, shared, 'stable');
if ~isempty(both)
    error('did2:build:ruleViolated', ...
        ['method_shared_and_own (statement %s): parameter variable(s) %s are ' ...
         'both inline and on the shared method %s; a changed shared setting is a ' ...
         'variant method document with parent_id.'], did2.document.idOf(statement), ...
        strjoin(both, ', '), mid);
end
end

function shared = pipelineVariables(pipeline, docs)
%PIPELINEVARIABLES Every step's parameter variables, the steps checked first.
if ~iscell(docs)
    if isstruct(docs); docs = num2cell(docs(:)'); else; docs = {docs}; end
end
bodies = cellfun(@asStruct, docs, 'UniformOutput', false);
did2.build.checkPipelineMembers(pipeline, bodies);
pid = did2.document.idOf(pipeline);
byId = containers.Map('KeyType', 'char', 'ValueType', 'double');
for k = 1:numel(bodies)
    b = bodies{k};
    if isstruct(b) && ~isempty(did2.document.idOf(b))
        byId(did2.document.idOf(b)) = k;
    end
end
shared = {};
nSteps = 0;
for k = 1:numel(bodies)
    b = bodies{k};
    r = blockView(b, 'directed_relation');   % either layout
    if ~isstruct(r) || ~isfield(r, 'relation') || ~isequal(edgeIds(b, 'parent_id'), {pid})
        continue;
    end
    if ~strcmp(did2.build.vocabularyHandle('relation', r.relation), 'member_of')
        continue;
    end
    child = edgeIds(b, 'child_id');
    if ~isscalar(child) || ~isKey(byId, child{1}); continue; end
    m = blockView(bodies{byId(child{1})}, 'method');   % a method step, either layout
    if ~isstruct(m); continue; end
    nSteps = nSteps + 1;
    shared = [shared, variableKeys(m)]; %#ok<AGROW>
end
if nSteps == 0
    error('did2:build:badOption', ...
        ['checkMethodSharedAndOwn: %s is a Group with no `method` step among the ' ...
         'documents given, so it is not a method pipeline.'], pid);
end
end

function tf = isGroupEntity(b)
t = did2.document.entityTypeOf(b);   % either layout, `entity_type` or `type`
tf = ~isempty(t) ...
    && strcmp(did2.build.vocabularyHandle('entity_type', t), 'group');
end

function keys = variableKeys(block)
keys = {};
if ~isfield(block, 'parameters') || ~isstruct(block.parameters)
    return;
end
p = block.parameters;
for k = 1:numel(p)
    if isfield(p, 'variable')
        key = termKey(p(k).variable);
        if ~isempty(key); keys{end+1} = key; end %#ok<AGROW>
    end
end
end

function s = termKey(term)
s = '';
if isstruct(term) && isfield(term, 'node') && ~isempty(term.node)
    s = char(term.node);
elseif isstruct(term) && isfield(term, 'name') && ~isempty(term.name)
    s = char(term.name);
elseif ischar(term) || isstring(term)
    s = char(term);
end
end

function tf = blankTerm(t)
tf = isempty(termKey(t));
end

function s = asStruct(d)
if isa(d, 'did2.document')
    s = d.documentProperties;
else
    s = d;
end
end

function ids = edgeIds(doc, name)
ids = {};
if ~isfield(doc, 'depends_on') || isempty(doc.depends_on)
    return;
end
for k = 1:numel(doc.depends_on)
    if iscell(doc.depends_on)
        d = doc.depends_on{k};
    else
        d = doc.depends_on(k);
    end
    if strcmp(char(d.name), name)
        if isfield(d, 'document_id')
            ids{end+1} = char(d.document_id); %#ok<AGROW>
        elseif isfield(d, 'value')
            ids{end+1} = char(d.value); %#ok<AGROW>
        end
    end
end
end
