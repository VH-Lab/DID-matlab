function [node, reason] = imageLabels(action, arg)
%IMAGELABELS The v1 `ontologyLabel` node on each document of a batch, for the
%   image migrators.
%
%   A per-document migrator cannot see another document, and a v1 image's
%   label is a separate `ontologyLabel` document whose `document_id` names
%   the image. So did2.convert.v1_to_v2 indexes every label of its batch here
%   before the first migrator runs (as did2.convert.fitInputSubjects), and
%   migrators_j.image_stack reads the node on its image: Decided by Jess
%   Haley, 2026-12-11 [an image's label is its variable] and 2026-12-12
%   [labelled masks migrate; maps wait for the dataset map] (did-schema
%   did_v2_go_forward_class_audit.md; did2.convert.imageLabelTerm holds the
%   table of nodes).
%
%   did2.convert.imageLabels('reset')         forget all
%   did2.convert.imageLabels('load', BODIES)  index every `ontologyLabel` in
%       the cell BODIES (structs or JSON text) by the id its `document_id`
%       names. Adds to what is held; v1_to_v2 resets first.
%   [NODE, REASON] = did2.convert.imageLabels('get', ID) the ontologyNode of
%       the one label naming the document ID, or '' with REASON:
%         'no_label'        no label in the batch names ID
%         'several_nodes'   labels naming ID state different nodes: none is
%                           read (Proposed (not decided): such an image is
%                           treated as unlabelled, so it migrates or is
%                           carried as before)
%
%   A label is found under either class name (did2.convert.
%   isOntologyLabelClass) and its block in either spelling
%   (`ontologyLabel.ontologyNode` as v1 writes it, `ontology_label.
%   ontology_node`), as did2.convert.foldGenericFiles reads it.
%
%   See also did2.convert.imageLabelTerm, did2.convert.consumeImageLabels.
arguments
    action (1,:) char {mustBeMember(action, {'reset', 'load', 'get'})}
    arg = []
end

persistent index
if isempty(index) || ~isa(index, 'containers.Map')
    index = containers.Map('KeyType', 'char', 'ValueType', 'any');
end
node = '';
reason = '';
switch action
    case 'reset'
        index = containers.Map('KeyType', 'char', 'ValueType', 'any');
    case 'load'
        bodies = arg;
        if isstruct(bodies); bodies = num2cell(bodies); end
        if ~iscell(bodies); bodies = {bodies}; end
        for k = 1:numel(bodies)
            b = bodies{k};
            if ischar(b) || (isstring(b) && isscalar(b))
                try
                    b = jsondecode(char(b));
                catch
                    continue;
                end
            end
            if ~isstruct(b) || ~isscalar(b) || ~isfield(b, 'document_class') ...
                    || ~isfield(b.document_class, 'class_name') ...
                    || ~did2.convert.isOntologyLabelClass(b.document_class.class_name)
                continue;
            end
            target = depValue(b, 'document_id');
            n = labelNode(b);
            if isempty(target) || isempty(n)
                continue;
            end
            if isKey(index, target)
                prev = index(target);
                if ~strcmp(prev, n)
                    index(target) = '<several>';
                end
            else
                index(target) = n;
            end
        end
    case 'get'
        id = char(string(arg));
        if isempty(id) || ~isKey(index, id)
            reason = 'no_label';
            return;
        end
        v = index(id);
        if strcmp(v, '<several>')
            reason = 'several_nodes';
            return;
        end
        node = v;
end
end

function n = labelNode(b)
n = '';
for blk = {'ontologyLabel', 'ontology_label'}
    if ~isfield(b, blk{1}) || ~isstruct(b.(blk{1})); continue; end
    s = b.(blk{1});
    for f = {'ontologyNode', 'ontology_node'}
        if isfield(s, f{1}) && (ischar(s.(f{1})) || isstring(s.(f{1}))) ...
                && strlength(string(s.(f{1}))) > 0
            n = strtrim(char(string(s.(f{1}))));
            return;
        end
    end
end
end

function v = depValue(b, name)
v = '';
if ~isfield(b, 'depends_on') || isempty(b.depends_on); return; end
d = b.depends_on;
if isstruct(d); d = num2cell(d); end
for k = 1:numel(d)
    e = d{k};
    if ~isstruct(e) || ~isfield(e, 'name') || ~strcmp(char(e.name), name); continue; end
    for f = {'value', 'document_id'}
        if isfield(e, f{1}) && (ischar(e.(f{1})) || isstring(e.(f{1}))) ...
                && strlength(string(e.(f{1}))) > 0
            v = char(string(e.(f{1})));
            return;
        end
    end
end
end
