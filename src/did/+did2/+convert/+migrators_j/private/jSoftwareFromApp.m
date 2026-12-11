function [software, swId, execEnv, appLeftover] = jSoftwareFromApp(preBody, opts)
%JSOFTWAREFROMAPP Fold a did_v1 `app` block into a `software` entity + the
%   per-run `execution_environment` (the R1 / TEAM-SIGN-OFF [software] model).
%
%   [SOFTWARE, SWID, EXECENV] = jSoftwareFromApp(PREBODY) reads PREBODY's `app`
%   block and returns the `software` entity body to emit alongside the caller's
%   document, its base.id (for a `software_id` edge on the statement), and the
%   `execution_environment` struct to place on `subject_interaction`.
%
%   Returns [] / '' / struct() when the app block carries no software name: no
%   identity means no entity and no edge. EXECENV may still be populated from a
%   nameless app block (the os/interpreter of the run is a fact about the run,
%   not about the software's identity).
%
%   'Components', true ([software components are named as their repo calls
%   them], Decided by Jess Haley, 2026-12-11): SOFTWARE is the component
%   that ran, named as its repository names it (did2.convert.
%   softwareComponent), "part of" its program's entity, which carries the
%   version (jSoftwareComponent); SWID is the component's id. A component
%   that is itself the program (JRCLUST), or a block with no url, is one
%   entity with its version, as before.
%
%   [SOFTWARE, SWID, EXECENV, APPLEFTOVER] = jSoftwareFromApp(..., ...
%       'RequireSession', TF) are the two ADDITIVE extensions that let
%   private/jMethodParameters.m stop carrying its own copy of this fold:
%
%     APPLEFTOVER    the source `app` block, WHOLE, when nothing could be made
%                    of it (no name, or RequireSession and no session). A
%                    caller with somewhere to park it -- method_parameters puts
%                    it in `other.app` -- keeps the block instead of dropping
%                    it. struct() whenever a `software` was minted, and
%                    struct() when there was no `app` block at all.
%     RequireSession false by default, which is exactly the behaviour every
%                    existing caller already gets. True additionally refuses to
%                    mint when base.session_id is empty, because
%                    `base.session_id` is "mustBeNonEmpty": true and v1_to_v2
%                    quarantines the SOURCE document when a body it produced
%                    fails -- so an unguarded mint turns a clean fold into a
%                    loss. When it refuses, EXECENV is returned EMPTY too and
%                    the whole block rides in APPLEFTOVER, so the os/
%                    interpreter facts are parked once rather than twice.
%
%   Existing 3-output callers are unaffected: MATLAB does not evaluate an
%   output a caller did not request, and the default option reproduces the old
%   control flow exactly.
%
%   ---------------------------------------------------------------------
%   THE DECLARATION, AND THE MIS-SCORE IT REPAIRS
%   ---------------------------------------------------------------------
%   BATCH-PASS-CONSUMES: app
%   BATCH-PASS-EMITS: app -> document: software
%
%   DID-schema's completion ladder scored `app` at rung 3 = `no`, in its own
%   words "the decided target(s) `software` are not all among what the migrator
%   emits today (nothing)". It IS emitted -- here, at six call sites
%   (vmspikefit, neuron_extracellular, jCalculation, jSorterOutput,
%   jMethodParameters, jrclust_clusters) -- and the ladder could not see it
%   because all three of its channels look for a name: a migrator file named
%   after the class (there is no `+migrators_j/app.m`), a batch post-pass, or
%   an `emitted_by` cross-reference. This file is named after neither the
%   source nor the target. Same tell as subjectStrainAssembly, softwareDedup
%   and ensembleMembership: work that landed under a different name and read
%   as work not done.
%
%   WHY THE SENTENCE IS HERE AND NOT ON jSoftware. jSoftware carries the
%   `'class_name','software'` literal and this file carries none -- but
%   jSoftware is called for several folds and has never heard of `app`, so it
%   cannot say what becomes of an `app` block. The declaration belongs to
%   whoever owns the FOLD. The grammar is the batch post-passes' own,
%   deliberately unchanged: one grammar, one place it can drift from
%   (tools/batch_pass_declarations.py, `scan_helpers`).
%
%   THE `nothing` BRANCH IS DELIBERATELY NOT DECLARED SEPARATELY. A nameless
%   or session-less app block yields no software and rides out in APPLEFTOVER,
%   which is a per-DOCUMENT outcome, not a per-CLASS one. The grammar's
%   `-> nothing` form states that a pass emits nothing for a class AT ALL --
%   resolveValidIntervals is dormant by signature and says so. Using it here
%   would assert this fold never fires, which is false at six call sites.
%
%   ---------------------------------------------------------------------
%   THE FIELD NAMES ARE READ TOLERANTLY, AND THAT IS A REPAIR
%   ---------------------------------------------------------------------
%   NDI's app template (ndi_common/database_documents/app.json on origin/main)
%   declares exactly:
%
%       name, version, url, os, os_version, interpreter, interpreter_version
%
%   But did2.convert.universalRenames RENAMES two of them before any migrator
%   runs -- universalRenames.m:145-164, renameAppBlockFields():
%
%       app.name    -> app.app_name
%       app.version -> app.app_version
%
%   (v2's `app` class spells them with the `app_` prefix.) The previous
%   implementation of this fold lived as a local function inside jCalculation.m
%   and read `app.name` / `app.version` ONLY. On the real pipeline
%   (did2.convert.v1_to_v2, which calls universalRenames FIRST) that field does
%   not exist by the time the migrator sees the body, so `name` came back empty,
%   the function returned early, and NO software entity and NO software_id edge
%   were produced for any real document -- while `execution_environment` (whose
%   four fields are already snake_case and so are NOT renamed) was populated
%   normally. Half the fold, silently.
%
%   It was invisible because the tests that cover it call the migrator DIRECTLY
%   with a hand-built body (testMigratorsJ.m:1707 --
%   `did2.convert.migrators_j.oridirtuning_calc(body)`), so they never run
%   universalRenames and never see the renamed field. That is the CLAUDE.md
%   lesson "a test written from the same premise as the code cannot catch the
%   code", arriving through the harness rather than through the premise.
%
%   So both spellings are accepted, snake/prefixed form first: `app_name` then
%   `name`, `app_version` then `version`. This is the jGetCharAny convention
%   already used across +migrators_j for exactly this reason.
%
%   Shared helper for the Brainstorm-J (+migrators_j) migrators.
arguments
    preBody (1,1) struct
    opts.RequireSession (1,1) logical = false
    opts.Components (1,1) logical = false
end

% `software` and `swId` are NOT pre-initialised: there is no early return in this
% function, so `[software, swId] = jSoftware(...)` at the end assigns both on
% every path, and initialising them here is dead. Flagged by GitHub code scanning
% (alerts 164/165) and confirmed by reading the control flow rather than assumed
% to be a false positive. `execEnv` IS pre-initialised, because the loop below
% only adds fields conditionally and it must be a struct either way.
execEnv = struct();
appLeftover = struct();

app = struct();
hasApp = false;
if isfield(preBody, 'app') && isstruct(preBody.app) && isscalar(preBody.app)
    app = preBody.app;
    hasApp = true;
end

% Per-run environment: the actual os/interpreter this run used. NOT renamed by
% universalRenames (already snake_case), so one spelling each.
envFields = {'os', 'os_version', 'interpreter', 'interpreter_version'};
for i = 1:numel(envFields)
    v = jGetChar(app, envFields{i});
    if ~isempty(v)
        execEnv.(envFields{i}) = v;
    end
end

name    = jGetCharAny(app, {'app_name', 'name'});
version = jGetCharAny(app, {'app_version', 'version'});
url     = jGetCharAny(app, {'url', 'app_url'});

sessionId = '';
datestamp = '';
if isfield(preBody, 'base') && isstruct(preBody.base) && isscalar(preBody.base)
    sessionId = jGetChar(preBody.base, 'session_id');
    datestamp = jGetChar(preBody.base, 'datestamp');
end

% [software components are named as their repo calls them] (Decided by Jess
% Haley, 2026-12-11, did-schema docs/plans/did_v2_go_forward_class_audit.md),
% amending [software is the program at its version]: the component that ran,
% named as its repository names it, "part of" its program at its version
% (did2.convert.softwareComponent); a component that is itself the program
% (JRCLUST), or an app block with no url, is one entity with its version.
% 'Components', true turns it on: jCalculation, for the calculator classes
% the line settles ("This settles #534 item 3 for the corpora's classes");
% the other callers write one entity named by v1's app.name, as before.
comp = did2.convert.softwareComponent(name, version, url);
if isempty(name) || comp.isProgram || ~opts.Components
    [software, swId] = jSoftware(name, version, url, sessionId, datestamp, ...
        'RequireSession', opts.RequireSession);
else
    [software, swId] = jSoftwareComponent(comp, version, url, sessionId, datestamp, ...
        'RequireSession', opts.RequireSession);
    if ~isempty(software) && ~comp.verified
        cls = '';
        if isfield(preBody, 'document_class') && isstruct(preBody.document_class)
            cls = jGetChar(preBody.document_class, 'class_name');
        end
        id = '';
        if isfield(preBody, 'base') && isstruct(preBody.base) && isscalar(preBody.base)
            id = jGetChar(preBody.base, 'id');
        end
        did2.convert.reportNote('software_component_unverified', cls, id, comp.why);
    end
end

% Nothing could be made of the block -> hand it back WHOLE so a caller with a
% parking slot keeps it. `isempty(software)` is the single test: it is true for
% both refusal reasons (no name, and RequireSession with no session), so this
% cannot drift out of step with jSoftware's guards the way a duplicated
% condition would.
%
% EXECENV IS CLEARED ONLY FOR A CALLER THAT ASKED FOR THE LEFTOVER (nargout>=4).
% That is not a stylistic nargout trick, it is the difference between the two
% callers, and both behaviours are pre-existing and deliberate:
%   - jCalculation asks for 3. Its class HAS a typed home for the environment
%     (subject_interaction.execution_environment), so a nameless app block must
%     still yield one -- this function's header has always said so ("the os/
%     interpreter of the run is a fact about the run, not about the software's
%     identity").
%   - jMethodParameters asks for 4. Its class has NO typed home, so it parks the
%     block in `other.app`; returning execEnv as well would write the same four
%     facts into `other` TWICE, under two different keys.
if hasApp && isempty(software)
    appLeftover = app;
    if nargout >= 4
        execEnv = struct();
    end
end
end
