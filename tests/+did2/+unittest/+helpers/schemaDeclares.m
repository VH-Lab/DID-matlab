function tf = schemaDeclares(className, steps)
%SCHEMADECLARES Does the v2 schema in use declare the field STEPS (a cellstr
%   path of field names) of class CLASSNAME? For a test whose expectation
%   changes when a did-schema change lands (e.g. [contrast metrics added],
%   Jess Haley, 2026-10-27: the fit entry's relative_max_gain, saturation_index
%   and sensitivity, written by the migrators only once the schema declares
%   them). False when the class or a step is not declared.
%
%   tf = did2.unittest.helpers.schemaDeclares('tuning_curve', ...
%       {'value', 'model_fit', 'metrics', 'relative_max_gain'})
arguments
    className (1,:) char
    steps cell
end
tf = false;
try
    cache = did2.schema.cache.shared();
    f = cache.getClass(className);
catch
    return;
end
if ~isempty(steps) && strcmp(steps{1}, 'value')
    % 'value' names the class's value cell, under whatever name the schema
    % gives it: `value` today, the kind's own name once the cell is named for
    % its kind ([a quantity cell is named for its kind], Jess Haley,
    % 2026-12-02; did-schema #414), as did2.build.gapPath reads it
    % It is read in the class that declares it (a value kind in CLASSNAME's
    % chain, or CLASSNAME itself), as the migrators' jSchemaHasPath reads it
    % ([contrast sensitivity is its calculator's shape], Jess Haley,
    % 2026-12-16, did-schema#591)
    try
        [cellName, ~, owner] = cache.valueCellField(className);
    catch
        cellName = '';
        owner = '';
    end
    if ~isempty(cellName)
        steps{1} = cellName;
        if ~isempty(owner) && ~strcmp(owner, className)
            try
                f = cache.getClass(owner);
            catch
                return;
            end
        end
    end
end
for k = 1:numel(steps)
    if ~isfield(f, 'fields') || isempty(f.fields)
        return;
    end
    fs = f.fields;
    if isstruct(fs); fs = num2cell(reshape(fs, 1, [])); end
    hit = [];
    for j = 1:numel(fs)
        if isstruct(fs{j}) && isfield(fs{j}, 'name') && strcmp(char(fs{j}.name), steps{k})
            hit = fs{j};
            break;
        end
    end
    if isempty(hit)
        return;
    end
    f = hit;
end
tf = true;
end
