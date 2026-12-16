function bodies = syncgraph(preBody)
%SYNCGRAPH Brainstorm-J migrator: did_v1 `syncgraph` is left for the clock pass.
%
%   [rig v1 ids by own file; syncgraph rebuilt] (2) (Jess Haley, 2026-12-11):
%   a v1 syncgraph keeps no id; its rule list is rebuilt as the session's rig
%   relations. Pass 1 returns it unchanged; did2.convert.resolveClockAlignment
%   lists it as not migrated.
%
%   HISTORY. Below, this header records the configuration shape this
%   migrator wrote while the schema kept the configuration classes. That
%   shape, and the code that wrote it, are gone (did-schema
%   did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-15 [configuration
%   shape removed]).
%
%   TEAM-SIGN-OFF [sync configuration], jess@walthamdatascience.com / 2026-08-08:
%     "... syncgraph -> `clock_alignment_policy`, earning its existence on
%      membership; both preserve base.id, and syncrule_id_# is un-tightened back
%      to NDI's optional."
%
%   ---------------------------------------------------------------------
%   GROUND TRUTH -- AND THE ONE PLACE TEMPLATE AND SCHEMA DISAGREE
%   ---------------------------------------------------------------------
%     git show origin/main:src/ndi/ndi_common/database_documents/daq/syncgraph.json
%        "depends_on": [ ],
%        "syncgraph": { "ndi_syncgraph_class": "ndi_syncgraph" }
%     git show origin/main:src/ndi/ndi_common/schema_documents/daq/syncgraph_schema.json
%        "depends_on": [ { "name": "syncrule_id", "mustbenotempty": 0} ]
%
%   The template's `depends_on` is EMPTY and the schema declares `syncrule_id`.
%   The WRITER settles it, and it agrees with the schema:
%
%     git show origin/main:src/ndi/+ndi/+time/syncgraph.m:845-851
%        ndi_document_obj_set{1} = ndi.document('syncgraph', ...
%           'syncgraph.ndi_syncgraph_class', class(obj), ...
%           'base.id', obj.id(), 'base.session_id', obj.session.id());
%        for i=1:numel(obj.rules)
%           ndi_document_obj_set{end+1} = obj.rules{i}.newdocument();
%           ndi_document_obj_set{1} = ndi_document_obj_set{1}. ...
%              add_dependency_value_n('syncrule_id', obj.rules{i}.id());
%        end
%
%   `add_dependency_value_n` names the entries `syncrule_id_1`, `syncrule_id_2`,
%   ... (did/document.m:349: `newName = [dependency_name '_' int2str(numel(d)+1)]`),
%   so this migrator reads BOTH the numbered family and a bare `syncrule_id`.
%
%   REPAIR 3 in the plan: `syncrule_id_#` was never invented -- what V_eta got
%   wrong was TIGHTENING NDI's `"mustbenotempty": 0` into a requirement. A
%   rule-less graph is LEGAL in NDI, and `clock_alignment_configuration_#` is
%   declared `min_count: 0` accordingly, so this migrator emits ZERO edges for a
%   rule-less graph rather than one blank one.
%
%   ---------------------------------------------------------------------
%   WHY THE CLASS EXISTS AT ALL (the T12 question, answered in the plan)
%   ---------------------------------------------------------------------
%   `syncgraph.addrule` / `removerule` both exist, so the set of rules IN FORCE
%   is not "every syncrule document in the session" -- a rule can be in the
%   database and not in the graph. Folding the edges onto `session` would
%   reconstruct a DIFFERENT set. That membership is the entire content of the
%   migrated document, which is why it carries no fields and only edges.
%
%   ---------------------------------------------------------------------
%   THE GUARD: NO SESSION => NO POLICY. PASS THE DOCUMENT THROUGH.
%   ---------------------------------------------------------------------
%   `clock_alignment_policy.session_id` is REQUIRED (mustBeNonEmpty: true) and
%   `must_refer_to_document_class: session` -- so it must name a session
%   DOCUMENT's `base.id`.
%
%   ---- THIS HEADER WAS WRONG, AND A CORPUS RUN PROVED IT ----------------
%   It used to say: "The writer sets `base.session_id` from `obj.session.id()`,
%   so it is normally a real session document -- which migrates 1:1 with its id
%   preserved ... so the edge resolves." That is FALSE, and it is false for a
%   reason this repo had already written down in another file:
%
%       ndi.document.m:57   mints base.id from a FRESH ndi.ido()
%       ndi.session.m:215   sets base.session_id from session.id() SEPARATELY
%
%   A session document's `base.id` is NOT its `base.session_id`. They are
%   different id spaces. So filling this edge from `preBody.base.session_id`
%   names a value no document carries, and it dangles EVERY TIME.
%
%   MEASURED, corpus run 31438980133 (`fd36421`), TWO corpora independently:
%
%       20211116   reference integrity: 1 orphan of 2814 edges
%                      1  clock_alignment_policy.session_id
%       B          reference integrity: 13 orphan(s) of 19069 edges
%                     13  clock_alignment_policy.session_id
%
%   20211116 holds exactly one syncgraph and B holds thirteen (its unconverted
%   census lists `13 syncrule`), so both are 100% OF THE CLASS -- 1 of 1 and
%   13 of 13. That total-saturation signature is the fingerprint of this whole
%   family of defect: a partially-wrong edge would dangle sometimes, an edge
%   filled from the wrong ID SPACE dangles every time.
%
%   The same B run is the positive control. It reports `quarantine_count: 0`,
%   `fragments: 0` and `silent-loss: 0 empty required edge(s), 0 vacuous
%   required field(s)` -- so the corpus was fully readable and the instrument
%   was working. The orphan is a real finding, not an artifact of a dead census.
%
%   `did2.convert.epochMint` refused this exact assumption and said so in its
%   own header ("the pass therefore INDEXES the session documents rather than
%   assuming the two strings are equal"). This migrator was written in parallel
%   and assumed it. Two files, one fact, opposite conclusions -- and only the
%   one that could not check was wrong.
%
%   SO THE FOLD IS NOW GATED, exactly as syncrule_mapping's is gated on the
%   epoch mint: a single-document migrator CANNOT resolve a session id to a
%   session document, because that is a corpus-wide lookup. Every real document
%   passes through until a batch pass fills the edge. `epochMint` already
%   builds precisely that index, so the fold un-gates by moving there -- it is
%   not blocked on new machinery, only on wiring it.
%
%   The guard ALSO still covers the two cases it always did, both of which
%   remain right -- emitting a blank REQUIRED edge is the failure that put
%   5,316 syncrule_mapping documents into the census while validating clean,
%   because +did2/+validate/references.m:90 SKIPS empty edges:
%
%     * no `base.session_id` at all;
%     * the sentinel '0000000000000000_0000000000000000' that
%       ndi.session.empty_id() produces ("no specific session" / "applies in any
%       session" -- +ndi/+session/empty_id.m). Pointing a REQUIRED edge at a
%       document that by construction does not exist is an orphan, not a fact.
%
%   `syncgraph` is NOT phase-8 deleted (schemas/V_eta/stable/syncgraph.json is
%   present and stable), so a passed-through document has a schema to validate
%   against -- the thing that made the image_stack passthrough impossible.
%
%   base.id IS PRESERVED ON BOTH BRANCHES, so `syncrule_mapping`'s `syncgraph_id`
%   edge -- and the live NDI query built on it -- resolves either way.
%
%   READS RAW v1 (did2.convert.rawV1Classes, 2026-10-27; Decided by Jess Haley,
%   2026-10-26 [migrators read raw v1], did-schema
%   V_eta_go_forward_class_audit.md): v1_to_v2 hands this migrator the document
%   exactly as v1 wrote it (NDI syncgraph.json + base.json at the locked
%   NDI-matlab `main`, 3cb19a8, as +ndi/+time/syncgraph.m newdocument writes
%   it; the template declares no edge, the writer adds syncrule_id_1.._N).
%   Every v1 field and where it goes; did2.convert.roundtrip.syncgraph rebuilds
%   the v1 document and testRawV1RoundTripDaq compares the two:
%
%     base.id, session_id, datestamp  -> the clock_alignment_policy's
%     base.name                       -> not written (the writer leaves '')
%     syncgraph.ndi_syncgraph_class   -> the software entity's name
%     depends_on syncrule_id_1.._N    -> clock_alignment_configuration_id, in
%                                        order (a bare syncrule_id first)
%
%   What the renamed path would have discarded is carried, carry-100, as
%   before; a field or edge no part of this migrator reads now carries the
%   document whole as v1 (private/jRawAccount, jRawCarry; carry-100, [fields outside the template
%   are malformed]).

arguments
    preBody (1,1) struct
end

% THE RAW READ (see READS RAW v1 above). A body did2.convert.
% resolveClockAlignment hands back (stamped did_v2) was accounted for in pass
% 1; its transient `session_document_id` stamp is read, never emitted.
src = preBody;
[preBody, collision, unplaced] = jRawAccount(src, ...
    struct('syncgraph', {{'ndi_syncgraph_class'}}), ...
    {'^syncrule_id(_\d+)?$', '^session_document_id$'});
if jRawCarry('syncgraph', src, collision, unplaced, 'carry-100')
    bodies = {src};
    return;
end

% [rig v1 ids by own file; syncgraph rebuilt] (2) (did-schema
% did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11): "a v1
% `syncgraph` keeps no id under [a rebuilt document may lose its id]: its rule
% list is rebuilt as the session's rig relations, its class name is not stored
% (T22)". Pass 1 leaves it as it is; did2.convert.resolveClockAlignment lists
% it as not migrated, once the batch is whole. The `clock_alignment_policy` it
% was written as before is gone (2026-12-15 [configuration shape removed]).
bodies = {src};
end
