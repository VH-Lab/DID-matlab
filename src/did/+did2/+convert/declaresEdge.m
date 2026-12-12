function tf = declaresEdge(className, edgeName, cache)
%DECLARESEDGE Does a class, or a class it inherits from, declare an edge?
%
%   TF = did2.convert.declaresEdge(CLASSNAME, EDGENAME) is true when the
%   loaded schema's class CLASSNAME or one of its superclasses declares the
%   depends_on entry EDGENAME. TF = did2.convert.declaresEdge(..., CACHE)
%   asks the schema cache CACHE ([] = the shared one). False for a class the
%   schema does not hold.
%
%   ASKED OF THE SCHEMA, so one code base writes the edges either schema
%   declares (CLAUDE.md section 3: the siblings change first). First use:
%   did-schema did_v2_go_forward_class_audit.md, Jess Haley, 2026-12-11 [no
%   rig edges on calculations]: "`acquisition_system_id` and `instrument_id`
%   are declared on `observation` and `manipulation`, not on every
%   interaction", so a writer of a calculation writes them only while the
%   schema still declares them there.
%
%   See also did2.convert.rigsAreStated.

if nargin < 3 || isempty(cache)
    try
        cache = did2.schema.cache.shared();
    catch
        tf = false;
        return;
    end
end
tf = false;
if ~cache.hasClass(className)
    return;
end
chain = cache.classChain(className);
for k = 1:numel(chain)
    s = cache.getClass(chain{k});
    if ~isfield(s, 'depends_on') || isempty(s.depends_on)
        continue;
    end
    deps = s.depends_on;
    if isstruct(deps); deps = num2cell(reshape(deps, 1, [])); end
    for j = 1:numel(deps)
        if isstruct(deps{j}) && isfield(deps{j}, 'name') && strcmp(char(deps{j}.name), edgeName)
            tf = true;
            return;
        end
    end
end
end
