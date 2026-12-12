function bodies = jClockAlignmentBodies(preBody, block, epochDocIdA, epochDocIdB)
%JCLOCKALIGNMENTBODIES did_v1 `syncrule_mapping` -> `clock_alignment` between
%   the two per-system references epochMint names.
%
%   BODIES = jClockAlignmentBodies(PREBODY, BLOCK, EPOCHDOCIDA, EPOCHDOCIDB)
%   returns {clock_alignment} (its ends the stamped `time_reference_id_1` /
%   `_2`, [device clocks on one epoch]) for the signed
%   sync-mapping model, or {} when the alignment cannot be stated without
%   inventing something. BLOCK is the `syncrule_mapping` property block.
%
%   THE CALLER IS RESPONSIBLE FOR THE GATE. This function is only reached with
%   two NON-EMPTY epoch DOCUMENT ids; see syncrule_mapping.m for why that gate is
%   closed on every did_v1 document today.
%
%   ---------------------------------------------------------------------
%   THE MODEL (TEAM-SIGN-OFF [sync mapping], 2026-08-08)
%   ---------------------------------------------------------------------
%       clock_alignment  ⊂ relation, polynomial      base.id PRESERVED
%          relation   ontology_term  "temporally aligned with"
%          cost       double
%          value      { coefficients, degree }       (on the `polynomial` block)
%          depends_on from_reference, to_reference,
%                     clock_alignment_configuration_id,
%                     clock_alignment_policy_id      -- all four REQUIRED
%
%   `mapping` -> `polynomial.value.coefficients` is a rename, not a reshape, and
%   the CONVENTION MATCHES EXACTLY -- which is the one thing that had to be
%   checked, because the two orders are silently interchangeable:
%
%     git show origin/main:src/ndi/ndi_common/schema_documents/ingestion/syncrule_mapping_schema.json
%        { "name": "mapping", "type": "matrix", "default_value": [1,0],
%          "documentation": "The mapping ([1xN] coefficients of a polynomial,
%                            high exponents first)" }
%
%   and polynomial.json says "Coefficients, HIGHEST ORDER FIRST -- MATLAB's
%   polyval convention". Same order. Nothing is reversed here, deliberately.
%
%   `degree` is stored and CHECKED (numel(coefficients) - 1) rather than derived:
%   did2 has no length predicate, so "which alignments are non-linear" -- the
%   interesting question about a clock mapping -- is expressible ONLY if degree
%   is a field. This is the same test that kept `axis.n`.
%
%   `relation` is written by NAME, 'temporally aligned with', through jLabel:
%   it takes the node the schema's term registry holds for that name and
%   none otherwise. "temporally aligned with" is a MAPPING predicate, not an
%   OWL-Time interval relation, so it cannot borrow relative_reference's
%   binding; did-schema gives it EMPTY:0000440 (Jess Haley 2026-11-10 [culture
%   and alignment nodes]), and a schema without that registration gets the
%   staged empty node, as before. No CURIE is invented here.
%
%   ---------------------------------------------------------------------
%   THE ENDPOINTS
%   ---------------------------------------------------------------------
%   SUPERSEDED 2026-10-26 ([device clocks on one epoch] (3)): the two ends are
%   the per-system references did2.convert.epochMint places on the epochs and
%   stamps here; the text below is the record of the earlier model.
%
%   v1's `epochnode_a` / `epochnode_b` each carry {epoch_id, epoch_session_id,
%   epochprobemap, epoch_clock, t0_t1, objectname, objectclass}. The plan
%   dissolves them into two `relative_reference` documents plus the `epoch`
%   document those anchor to:
%
%       relative_to   -> the epoch document        (REQUIRED -- team call)
%       value.clock   <- epoch_clock
%       value.start   <- t0_t1(1)     value.end <- t0_t1(2)
%       base.name     <- objectname
%
%   `objectname` on `base.name` is not decoration. It is string-matched across
%   THREE syncrules and the syncgraph -- re-enumerated 2026-08-11 by grepping
%   `epochnode_[ab].objectname` for MATCH sites (not mentions) on NDI
%   `origin/main`:
%
%     +time/syncgraph.m                          :280 :283
%     +time/+syncrule/commonTriggersOverlappingEpochs.m  :110-113, :158-159
%     +time/+syncrule/filefind.m                 :133-136
%     +time/+syncrule/randomPulses.m             :104-107, :152-153
%
%   THE OLD CITATION READ "eight live NDI sites (syncgraph.m:280, :283, :406-407;
%   ctoe.m:157-158; filefind.m:133-134)" AND OMITTED randomPulses ENTIRELY.
%   `randomPulses.m:152-153` carries the byte-identical
%   `ndi.query('syncrule_mapping.epochnode_a.objectname','exact_string',...)`
%   pair that commonTriggersOverlappingEpochs does. That is the part that could
%   cost work: a #58-style repair validated against the two cited syncrules
%   would pass while silently breaking the third.
%
%   `ctoe.m` DOES NOT EXIST -- `git ls-tree origin/main | grep -ci ctoe.m` is 0.
%   It is a local abbreviation for commonTriggersOverlappingEpochs (used at
%   syncrule.m:44), so this was shorthand rather than fabrication; but no grep
%   for the cited filename can confirm the claim, which is the whole problem
%   with citing a name that is not the file's name. Its real lines are 158-159.
%
%   The plan's own repair list says it is otherwise
%   "recoverable ONLY VIA epoch.instrument_id". Until the epoch pass carries
%   instrument_id, keeping it on the reference is what stops #58's repair being
%   undone by this build.
%
%   NO TIMES => NO REFERENCE. A reference whose extent is NaN is a hollow
%   document -- the thing silentLoss and isFragment exist to catch -- so a node
%   with clock 'no_time' or a non-finite t0/t1 yields NO reference, and this
%   function then returns {} rather than a clock_alignment with a blank REQUIRED
%   edge. Same rule, same wording, as did2.convert.epochClockReferences.
%
%   Shared helper for the Brainstorm-J (+migrators_j) clock-alignment migrators.

bodies = {};

coeffs = readMatrix(block, {'mapping'});
if isempty(coeffs) || ~isnumeric(coeffs) || ~all(isfinite(coeffs(:)))
    return;   % no polynomial => no alignment to state
end
coeffs = double(coeffs(:)');

sessionId = '';
datestamp = '';
if isfield(preBody, 'base') && isstruct(preBody.base)
    if isfield(preBody.base, 'session_id'); sessionId = preBody.base.session_id; end
    if isfield(preBody.base, 'datestamp');  datestamp  = preBody.base.datestamp;  end
end
if isempty(datestamp); datestamp = did2.convert.migrationTime(); end

% [device clocks on one epoch] (3) (Decided by Jess Haley, 2026-10-26, did-schema
% V_eta_go_forward_class_audit.md): "A v1 `syncrule_mapping` becomes a
% `clock_alignment` between those two references" -- the per-system
% relative_time_references on the epochs (referent: the acquisition system).
% did2.convert.epochMint ties each endpoint to its system, checks objectname /
% objectclass / epochprobemap against it, and stamps the two reference ids
% (`time_reference_id_1` / `_2`); with either missing nothing is folded and the
% mapping stays, carried. This function mints no endpoint reference of its own.
refA = jSyncDependency(preBody, 'time_reference_id_1');
refB = jSyncDependency(preBody, 'time_reference_id_2');
if isempty(epochDocIdA) || isempty(epochDocIdB) || isempty(refA) || isempty(refB)
    return;
end

% The two edges v1 already writes, and which V_eta had replaced with a phantom.
% `syncgraph_id` is RESTORED here as `clock_alignment_policy_id` and
% `syncrule_id` as `clock_alignment_configuration_id`; both target documents
% preserve their base.id through their own migrators (converted OR passed
% through), so these resolve either way.
policyId = jSyncDependency(preBody, 'syncgraph_id');
configId = jSyncDependency(preBody, 'syncrule_id');
if isempty(policyId) || isempty(configId)
    return;   % NEVER emit an empty required edge -- the epochid lesson, 5,316 docs
end

% did-schema #88: `clock_alignment` < relation, polynomial, built through
% did2.build: its two endpoints are `input_id` / `output_id`
% (`from_reference` / `to_reference` before), each a relative_time_reference.
if did2.convert.rigsAreStated()
    % [clock alignment edge names] (1), [clock alignment terms] (3) (did-schema
    % did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11): the alignment
    % points at the "temporally aligned with" relation between its two devices
    % by `device_alignment_id`, which replaces the configuration and policy
    % edges; the policy (the v1 syncgraph) keeps no id ([rig v1 ids by own
    % file; syncgraph rebuilt] (2)).
    relId = deviceAlignmentOf(preBody, block, configId);
    if isempty(relId)
        did2.convert.reportNote('clock_alignment_no_device_relation', 'syncrule_mapping', ...
            baseField(preBody, 'id', ''), ['no "temporally aligned with" relation joins ' ...
            'the devices of its two epochs ([clock alignment edge names] (1))']);
        return;
    end
    edges = struct('input_id', refA, 'output_id', refB, 'device_alignment_id', relId);
else
    edges = struct('input_id', refA, 'output_id', refB, ...
        'clock_alignment_configuration_id', configId, ...
        'clock_alignment_policy_id', policyId);
end
value = polynomialValue(coeffs);
if isempty(value)
    return;   % a polynomial of higher degree waits for a corpus with one
end
f = struct('value', value, 'relation', jLabel('temporally aligned with'));
if declaresOwnField('clock_alignment', 'cost')
    % [field meanings batch 2] (3) (Jess Haley, 2026-12-11): `cost` leaves
    % `clock_alignment` (every corpus v1 cost is 1; the v1 rebuild writes 1).
    % Written only while the schema still declares it.
    f.cost = readCost(block);
end
o = {'SessionId', char(sessionId), 'CreationTimestamp', datestamp, ...
    'Validate', false, 'Edges', edges, 'Id', baseField(preBody, 'id', '')};
align = did2.build.document('clock_alignment', f, o{:});
bodies = {align};
end

function v = polynomialValue(coeffs)
%POLYNOMIALVALUE The clock alignment's polynomial cell, in the shape the schema declares.
%   [a coefficient entry names its power] (did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11): "a clock
%   alignment writes two entries, variable slope (STATO:0000656) with power 1
%   and no unit, and variable intercept (STATO:0000657) with power 0 in second
%   (UO:0000010); `degree` stays". The intercept's unit is om:second-Time
%   ([clock shift is in om:second-Time], did_v2_go_forward_class_audit.md), the term
%   registry's second, not UO:0000010. v1 stored the mapping highest power first
%   (NDI ndi.time.timemapping), so COEFFS(1) is the slope and COEFFS(2) the
%   intercept. "A polynomial of higher degree waits for a corpus that has one":
%   a mapping of any other length gives [] once the entries are declared. On a
%   schema whose `polynomial.coefficients` is still a matrix the coefficients
%   are written as that matrix, as before.
v = [];
if ~coefficientsAreEntries()
    v = struct('coefficients', coeffs, 'degree', numel(coeffs) - 1);
    return;
end
if numel(coeffs) ~= 2
    return;
end
noUnit = [];   % no unit: the field is not given (did2.build refuses a blank term)
entries = struct( ...
    'variable', {struct('node', 'STATO:0000656', 'name', 'slope'), ...
                 struct('node', 'STATO:0000657', 'name', 'intercept')}, ...
    'symbol', {'', ''}, ...
    'numeric', {coeffs(1), coeffs(2)}, ...
    'unit', {noUnit, struct('node', 'om:second-Time', 'name', 'second')}, ...
    'power', {1, 0});
v = struct('coefficients', entries, 'degree', 1);
end

function tf = coefficientsAreEntries()
% does the loaded schema declare `polynomial.coefficients` as named entries
% (a structure with `power`), rather than a matrix?
tf = false;
try
    s = did2.schema.cache.shared().getClass('polynomial');
catch
    return;
end
if ~isfield(s, 'fields'); return; end
cell1 = fieldDef(s.fields, 'polynomial');
if isempty(cell1) || ~isfield(cell1, 'fields'); return; end
c = fieldDef(cell1.fields, 'coefficients');
tf = ~isempty(c) && strcmp(char(c.type), 'structure') && isfield(c, 'fields') ...
    && ~isempty(fieldDef(c.fields, 'power'));
end

function tf = declaresOwnField(className, name)
tf = false;
try
    s = did2.schema.cache.shared().getClass(className);
catch
    return;
end
if isfield(s, 'fields')
    tf = ~isempty(fieldDef(s.fields, name));
end
end

function d = fieldDef(defs, name)
d = [];
if isstruct(defs); defs = num2cell(reshape(defs, 1, [])); end
if ~iscell(defs); return; end
for k = 1:numel(defs)
    if isstruct(defs{k}) && isfield(defs{k}, 'name') && strcmp(char(defs{k}.name), name)
        d = defs{k};
        return;
    end
end
end

function id = deviceAlignmentOf(preBody, block, ruleId)
%DEVICEALIGNMENTOF The id of the device relation a v1 clock mapping was computed under.
%   The mapping's two epochs are each a rig's: epochnode_a/b.objectname is the
%   v1 daqsystem's name (NDI ndi.time.syncgraph), and the rig's device is that
%   daqsystem's. Of the session's device relations (did2.convert.
%   rigAlignments) the one between those two devices, either way round, is
%   taken; when several are, the one the mapping's v1 syncrule_id became.
%   [a clock mapping points at its own device pair] (did-schema
%   did_v2_go_forward_class_audit.md): `device_alignment_id` names the
%   relation of the two devices the mapping relates, and the v1 syncrule_id
%   only breaks a tie (the corpora's v1 mappings name the filefind rule while
%   relating the two Spike2 rigs: B and Dab, 2,484 of 2,484, identity
%   mappings). '' when no relation joins the two devices (the mapping is then
%   carried whole as v1).
id = '';
sid = '';
if isfield(preBody, 'base') && isstruct(preBody.base) && isfield(preBody.base, 'session_id')
    sid = char(preBody.base.session_id);
end
names = {nodeName(block, 'epochnode_a'), nodeName(block, 'epochnode_b')};
if isempty(sid) || any(cellfun(@isempty, names))
    return;
end
S = did2.convert.rigFileKinds('systems');
devs = cell(1, 2);
for j = 1:2
    hit = strcmp({S.session_id}, sid) & strcmp({S.name}, names{j});
    if nnz(hit) ~= 1
        return;
    end
    devs{j} = S(hit).id;
end
A = did2.convert.rigAlignments(sid);
joins = arrayfun(@(a) (strcmp(a.child_id, devs{1}) && strcmp(a.parent_id, devs{2})) ...
    || (strcmp(a.child_id, devs{2}) && strcmp(a.parent_id, devs{1})), A);
A = A(joins);
if isempty(A)
    return;
end
own = strcmp({A.rule_id}, char(ruleId));
if any(own)
    A = A(own);
end
id = A(1).id;
end

function n = nodeName(block, node)
n = '';
if isstruct(block) && isfield(block, node) && isstruct(block.(node)) ...
        && isfield(block.(node), 'objectname')
    n = strtrim(char(block.(node).objectname));
end
end


function v = readCost(block)
v = 0;
if isstruct(block) && isfield(block, 'cost') && isnumeric(block.cost) ...
        && isscalar(block.cost) && isfinite(block.cost)
    v = double(block.cost);
end
end

function m = readMatrix(block, names)
m = [];
if ~isstruct(block); return; end
for k = 1:numel(names)
    if isfield(block, names{k}) && isnumeric(block.(names{k}))
        m = block.(names{k});
        return;
    end
end
end

function v = baseField(bodyStruct, name, default)
if strcmp(name, 'id') && ~isempty(did2.document.idOf(bodyStruct))
    v = did2.document.idOf(bodyStruct);   % either layout: `id` flat, `base.id` nested
    return;
end
v = default;
if isfield(bodyStruct, 'base') && isstruct(bodyStruct.base) ...
        && isfield(bodyStruct.base, name) && ~isempty(bodyStruct.base.(name))
    v = bodyStruct.base.(name);
end
end
