function t = imageLabelTerm(node)
%IMAGELABELTERM What a v1 `ontologyLabel` node on an image means in v2.
%
%   T = did2.convert.imageLabelTerm(NODE) for the ontologyNode of a v1
%   `ontologyLabel` whose `document_id` names an `imageStack`. T has
%     role      'image'  the label is the variable of the observation the
%                        image migrates to
%               'mask'   the image is a mask: a `logical` calculation whose
%                        variable is T.variable, with the condition
%                        Location = T.location
%               'map'    a closest identifier map: carried whole as v1 and
%                        reported by id as needing the dataset map
%               ''       not one of the image labels these decisions name:
%                        the image migrates (or is carried) as before
%     variable  {node, name} the statement's variable ([] for a map or '')
%     location  {node, name} the Location (NCIT:C25341) condition's term, or []
%     node      NODE as given
%
%   Decided by Jess Haley, 2026-12-11 [an image's label is its variable]
%   (did-schema did_v2_go_forward_class_audit.md; did-schema #535): "a label
%   on an image is the `variable` of the observation (or calculation) its
%   `imageStack` migrates to ... An obsolete label node is written as the
%   replacement empty-ontology names, as the Haley v2 import does (its
%   decisions #113 and #102): EMPTY:0000130 arena mask -> variable Imaging
%   Region of Interest (NCIT:C85402) with the condition Location = arena
%   (EMPTY:0000326); EMPTY:0000131 bacterial patch mask -> NCIT:C85402 with
%   Location = bacterial patch (EMPTY:0000325); EMPTY:0000132 closest
%   identifier map -> nearest bacterial patch (EMPTY:0000297); EMPTY:0000129
%   video recording -> Video Recording (NCIT:C91063); EMPTY:0000133 is
%   kept." Decided by Jess Haley, 2026-12-12 [labelled masks migrate; maps
%   wait for the dataset map]: (1) a labelled mask migrates as [migrated
%   masks are logical] decided, a `logical` calculation whose variable and
%   Location condition come from its label's node; (2) a closest identifier
%   map (EMPTY:0000132) stays carried whole as v1 and is reported by id as
%   needing the dataset map. The table of these nodes: image_stack and
%   did2.convert.consumeImageLabels read it; NDI-matlab keeps a copy,
%   ndi.migrate.internal.imageLabelTerm (its CI puts DID-matlab V2 on the
%   path), which its TestOntologyLabelSubjects compares with this one.
%
%   See also did2.convert.imageLabels, did2.convert.consumeImageLabels.
arguments
    node
end
node = strtrim(char(string(node)));
t = struct('role', '', 'variable', [], 'location', [], 'node', node);
roi = {'NCIT:C85402', 'Imaging Region of Interest'};
switch upper(node)
    case 'EMPTY:0000130'   % arena mask
        t.role = 'mask';
        t.variable = term(roi);
        t.location = term({'EMPTY:0000326', 'arena'});
    case 'EMPTY:0000131'   % bacterial patch mask
        t.role = 'mask';
        t.variable = term(roi);
        t.location = term({'EMPTY:0000325', 'bacterial patch'});
    case 'EMPTY:0000132'   % closest identifier map: waits for the dataset map
        t.role = 'map';
    case 'EMPTY:0000129'   % video recording
        t.role = 'image';
        t.variable = term({'NCIT:C91063', 'Video Recording'});
    case 'EMPTY:0000133'   % kept
        t.role = 'image';
        t.variable = term({'EMPTY:0000133', 'bacterial patch fluorescence image (normalized)'});
end
end

function s = term(nn)
% the registered term (did2.convert.registeredTerm: the registry's label when
% it holds the node, else the name given)
s = did2.convert.registeredTerm(nn{1}, nn{2});
end
