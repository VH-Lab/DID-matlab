function bodies = jrclust_clusters(preBody)
%JRCLUST_CLUSTERS Brainstorm-J migrator: did_v1 jrclust_clusters -> a body-backed
%   `calculation` with value kind `label` (the per-spike cluster assignments) +
%   an opaque_body + the session anchor (+ software and run documents).
%
%   Routed from did2.convert.v1_to_v2 only when TargetVersion == 'V_eta'.
%   jrclust_clusters is a JRCLUST spike-sorting RESULT on an extracellular
%   recording: the cluster label of each spike, held in an external JRCLUST
%   results file (*_res.mat). NDI's writer attaches no file to this document;
%   it records only that file's MD5 checksum. Emitted (see the body):
%
%       calculation (value kind `label`)  the id-preserved handle (its base.id
%                          IS the v1 id), about the sorted electrode (`entity_id`
%                          = element_id, else subject_id); variable OBI:0000648
%                          "clustered data set" ([term picks batch 1] (2)); method
%                          {term: wikidata:Q2003571 "Spike sorting"}; `data_body`
%                          true and no inline value; `time_reference_id` -> the
%                          anchor; `software_id` -> the software; and
%                          `operating_system_id` / `interpreter_id` when the `app`
%                          block records them. Its `input_id` edges are added
%                          later, by did2.convert.resolveEpochProbemap ([sorter
%                          input]).
%       opaque_body        the value: `owner_id` -> the calculation, format
%                          EDAM:format_2333; carries the source's `files` /
%                          `file` block when there is one, and the *_res.mat MD5
%                          checksum in its notes. No keys: there is no array here
%                          to key ([sorter keys], see the body).
%       relative_time_reference  the 'during' session anchor (jSessionAnchor).
%       software           the `app` block's program, or, with none, one named
%                          'jrclust' (a calculation requires its `software_id`).
%       software (0-2)     the run's operating system and interpreter, when the
%                          `app` block records them (jRunEntities).
%       assertion (value kind `text`)  each software's version, when given
%                          (jSoftware).
%
%   1 -> 4 at least; more with the run's software and the version assertions.
%   NOTE: the individual sorted UNITS are the separate neuron_extracellular
%   docs (each a set of calculations about the sorted unit's entity); this doc
%   is the run's label series, not the units.
%
%   ---------------------------------------------------------------------
%   THE `app` BLOCK WAS BEING DROPPED ON THE FLOOR (repaired here)
%   ---------------------------------------------------------------------
%   STATUS OF THIS REPAIR: NOT RUN. There is no MATLAB in the environment it was
%   written in. The gate is tests/+did2/+unittest/testMigratorsJAppFold.m, unrun.
%
%   `jrclust_clusters` declares the `app` superclass on NDI origin/main --
%   read from the template, not from memory:
%
%     git show origin/main:src/ndi/ndi_common/database_documents/apps/jrclust/jrclust_clusters.json
%         superclasses: [ base.json, app.json ]
%
%   This migrator BUILDS NEW BODIES, so before this repair the source block had
%   no successor among the emitted documents and every app.name / app.version /
%   app.url was discarded. No counter saw it:
%   silentLoss counts empty edges, vacuous fields and fragments, and a source
%   block with no successor is none of the three.
%
%   R1 (TEAM-SIGN-OFF [software], did-schema/schemas/V_eta_tenet_audit.md) says
%   what it becomes: a `software` ENTITY referenced by the calculation's
%   `software_id` (jSoftwareFromApp). The run's os / interpreter become two more
%   `software` entities on the calculation's `operating_system_id` /
%   `interpreter_id` edges (jRunEntities). With no program name in the block,
%   the software is the sorter by name, 'jrclust', as jCalculation does for a
%   calculator with no app block.
%
%   RequireSession is TRUE: base.session_id is mustBeNonEmpty and v1_to_v2
%   quarantines the SOURCE when a body it produced fails. It removes nothing --
%   the calculation, the body and the anchor all take the same session_id, so a
%   sessionless document already fails on those three; the guard only makes it
%   impossible for the new body to be the cause.

arguments
    preBody (1,1) struct
end

% READS RAW v1 (did2.convert.rawV1Classes; Decided by Jess Haley, 2026-10-26
% [migrators read raw v1]): the document exactly as NDI's writer
% (+ndi/+fun/+probe/+import/+jrclust/probe.m) wrote it, with no
% universalRenames and no superclass migrator (none exists for `base` or
% `app`; the old +migrators/jrclust_clusters.m, a rename of
% res_mat_MD5_checksum, was never reached and is deleted). The checksum is read
% in either spelling; identity through jRawBody; the `app` block in either
% spelling (jSoftwareFromApp, checked by did2.convert.v1read.readApp).
% THE SETTINGS-FILE NAME IS NOT CARRIED (Decided by Jess Haley, 2026-11-11
% [jrclust settings-file name dropped], replacing [one-reading quick answers]
% Q5): the name the writer sets from its `prmName` option -- base.name, or the
% Soph vintage's ndi_document.name 'jrclust.prm' -- is dropped before the
% checks below (did2.convert.jrclustSettingsNameDropped), so a document whose
% only extra is that name migrates to its decided shape. base.name is not
% written (#73 item 54). It is a recorded difference from v1: the round trip
% lists it as an accepted loss (did2.convert.roundtrip.wholeBatch). What else
% universalRenames would have discarded (another `ndi_document` field beside
% `base`, or one it states differently from `base`; a depends_on version)
% still carries the document as the renamed path did (carry-100). Every other
% v1 field is accounted for (unreadFields): one this fold reads nowhere
% carries the document whole as v1. A carry is the untouched v1 source.
% Inverse: did2.convert.roundtrip.jrclust_clusters.
raw = preBody;
reading = did2.convert.jrclustSettingsNameDropped(raw);
preBody = jRawBody(reading, 'jrclust_clusters');
collision = jResponseRenameCollisions(reading, cell(0, 3));
if ~isempty(collision)
    % carry-register: carry-100 (a rename-era clash: [rename clashes are malformed])
    did2.convert.reportNote('carried_as_v1', 'jrclust_clusters', char(did2.document.idOf(preBody)), ...
        ['[carry-100] malformed: outside the NDI template, unplaced: ' strjoin(collision, ', ')]);
    bodies = {raw};
    return;
end
unplaced = unreadFields(preBody);
% a field, block or edge outside the template ([fields outside the template
% are malformed], carry-100), or a template field whose value this fold
% cannot place, stated as `path (why)` (no register row yet)
isValue = contains(unplaced, ' (');
if jRawCarry('jrclust_clusters', raw, {}, unplaced(~isValue), 'carry-100', unplaced(isValue))
    bodies = {raw};
    return;
end

blk = getBlock(preBody, 'jrclust_clusters');

subjectId = firstNonEmpty(dependencyValue(preBody, 'element_id'), ...
    dependencyValue(preBody, 'subject_id'));
sessionId = baseField(preBody, 'session_id', '');
obsId     = baseField(preBody, 'id', '');
if isempty(obsId)
    % no v1 id: derived from the document's content ([ids from content when
    % v1 states none], Jess Haley, 2026-11-12)
    obsId = did2.convert.contentId('jrclust_clusters observation', preBody);
end

% did-schema #88: built through did2.build. The cluster assignment is a
% `count` observation of the recording element; its value is the JRCLUST
% results file, an opaque_body (a binary file, not a sampled array: #88's
% sampled_body requires keys and this file states none). `data_body` IS true
% (did-schema data_body AMENDMENT 5, rule `value_inline_or_body`: no inline
% value, so the value is in data bodies) and no `data_type` is given (Jess
% Haley, 2026-10-21: an opaque_body's `format` term is its encoding). See
% jSorterOutput.
anchor = jSessionAnchor(preBody, 'during');
[software, swId, execEnv] = jSoftwareFromApp(preBody, 'RequireSession', true);
% a calculation names the run's operating system and interpreter
% (operating_system_id / interpreter_id), as jCalculation does
[runDocs, osId, interpreterId] = jRunEntities(preBody, execEnv);
if isempty(swId)
    % a calculation requires its calculator (`software_id`, rule
    % require_inherited); with no v1 `app` block it is the sorter by name, as
    % jCalculation does for a calculator with no app block
    [software, swId] = jSoftware('jrclust', '', '', jSid(preBody), jStamp(preBody), ...
        'RequireSession', true);
end
swOpt = {'OperatingSystemId', osId, 'InterpreterId', interpreterId};
if ~isempty(swId); swOpt = [swOpt, {'SoftwareId', swId}]; end
% 2026-10-21: a CALCULATION with the `label` value kind (TEAM-SIGN-OFF
% [spike-sorter output] 2026-09-29), about the sorted electrode; its input
% edges are added by did2.convert.resolveEpochProbemap ([sorter input], Jess
% Haley 2026-10-21). [sorter keys] says "keys [spike]" applies where the bytes
% are an array; NDI's writer (+ndi/+fun/+probe/+import/+jrclust/probe.m)
% attaches NO file to this document -- only res_mat_MD5_checksum of an
% external jrclust_res.mat -- so there is no array here to key, and no spike
% count to size a key with. The body stays an opaque_body; raised, not decided.
% [data analysis is the general method] (Decided by Jess Haley, 2026-10-30,
% did-schema V_eta_go_forward_class_audit.md; docs/V2_PLAN.md G29): JRCLUST's
% method term is wikidata:Q2003571 "Spike sorting", as kilosort and kiasort
% already write it (jSorterOutput, [method terms are general]); JRCLUST itself
% is the `software` entity on software_id.
spikeSorting = jMethod(did2.convert.registeredTerm('wikidata:Q2003571', 'Spike sorting'));
obs = jStatement(preBody, 'calculation', subjectId, ...
    did2.convert.registeredTerm('OBI:0000648', 'clustered data set'), [], 'DataBody', true, ...
    'Fields', struct('method', spikeSorting), ...
    'TimeReferenceIds', {did2.document.idOf(anchor)}, swOpt{:}, 'Id', obsId, 'ValueKind', 'label');
md5 = jGetCharAny(blk, {'res_mat_md5_checksum', 'res_mat_MD5_checksum'});
o = jOpts(preBody);
if ~isempty(md5)
    o = jOpts(preBody, 'Notes', sprintf('JRCLUST results (res_mat_MD5_checksum: %s)', md5));
end
body = did2.build.opaqueBody(did2.document.idOf(obs), did2.build.formatTerm('EDAM:format_2333'), o{:});
if isfield(preBody, 'files'); body.files = preBody.files; end
if isfield(preBody, 'file');  body.file  = preBody.file;  end
bodies = [{obs, body, anchor}, software, runDocs];
end

% ===================== every field accounted for ===========================

function c = unreadFields(preBody)
%UNREADFIELDS The v1 fields this fold reads nowhere that hold a value: a
%   top-level block other than the five jrclust/probe.m writes (plus a `files`
%   / `file` block, which rides on the body); a jrclust_clusters field other
%   than the checksum, or the checksum in both spellings with different
%   values; an `app` field outside NDI's app.json; a depends_on edge other than
%   element_id (or subject_id, read when there is no element_id).
c = {};
known = {'document_class', 'depends_on', 'base', 'app', 'jrclust_clusters', ...
    'files', 'file'};
top = fieldnames(preBody);
for k = 1:numel(top)
    if ~any(strcmp(top{k}, known)) && ~isEmptyValue(preBody.(top{k}))
        c{end+1} = top{k}; %#ok<AGROW>
    end
end
blk = getBlock(preBody, 'jrclust_clusters');
fns = fieldnames(blk);
for k = 1:numel(fns)
    if ~any(strcmp(fns{k}, {'res_mat_MD5_checksum', 'res_mat_md5_checksum'})) ...
            && ~isEmptyValue(blk.(fns{k}))
        c{end+1} = ['jrclust_clusters.' fns{k}]; %#ok<AGROW>
    end
end
if isfield(blk, 'res_mat_MD5_checksum') && isfield(blk, 'res_mat_md5_checksum') ...
        && ~isequaln(blk.res_mat_MD5_checksum, blk.res_mat_md5_checksum)
    c{end+1} = 'jrclust_clusters.res_mat_md5_checksum (differs from res_mat_MD5_checksum)';
end
c = [c, appRest(preBody)];
deps = did2.convert.v1read.readDependsOn(preBody);
for k = 1:numel(deps)
    nm = deps(k).name;
    if isempty(deps(k).document_id) || strcmp(nm, 'element_id') ...
            || (strcmp(nm, 'subject_id') && isempty(dependencyValue(preBody, 'element_id')))
        continue;
    end
    c{end+1} = ['depends_on ' nm]; %#ok<AGROW>
end
end

function c = appRest(preBody)
c = {};
a = did2.convert.v1read.readApp(preBody);
ex = fieldnames(a.extra);
for k = 1:numel(ex)
    if ~isEmptyValue(a.extra.(ex{k}))
        c{end+1} = ['app.' ex{k}]; %#ok<AGROW>
    end
end
end

function tf = isEmptyValue(v)
if isstruct(v)
    tf = true;
    for k = 1:numel(v)
        fns = fieldnames(v(k));
        for j = 1:numel(fns)
            if ~isEmptyValue(v(k).(fns{j}))
                tf = false;
                return;
            end
        end
    end
elseif isstring(v)
    tf = isempty(v) || all(strlength(v) == 0);
else
    tf = isempty(v);
end
end

% ===================== small helpers =======================================

function t = otTerm(name)
t = struct('node', '', 'name', name);
end

function b = getBlock(bodyStruct, name)
b = struct();
if isfield(bodyStruct, name) && isstruct(bodyStruct.(name)); b = bodyStruct.(name); end
end

function v = getField(block, name)
v = [];
if isfield(block, name); v = block.(name); end
end

function v = charField(x, default)
v = default;
if ~isempty(x) && (ischar(x) || isstring(x)); v = char(x); end
end

function s = firstNonEmpty(varargin)
s = '';
for k = 1:numel(varargin)
    if ~isempty(varargin{k}); s = varargin{k}; return; end
end
end

function v = dependencyValue(bodyStruct, name)
v = '';
if isfield(bodyStruct, 'depends_on') && isstruct(bodyStruct.depends_on)
    for k = 1:numel(bodyStruct.depends_on)
        d = bodyStruct.depends_on(k);
        if isfield(d, 'name') && strcmp(d.name, name)
            if isfield(d, 'value') && ~isempty(d.value)
                v = char(d.value);
            elseif isfield(d, 'document_id') && ~isempty(d.document_id)
                v = char(d.document_id);
            end
            return;
        end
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
