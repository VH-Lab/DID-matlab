function value = timeValue(options)
%TIMEVALUE A time's value: its start and end cells, with what the schema declares.
%
%   VALUE = did2.build.timeValue('StartSeconds', S, 'EndSeconds', E, ...)
%   builds the `value` struct ({start, end}) of a time of the time model
%   (did-schema #306), for a `time_reference` document
%   (did2.build.timeReference), for an interaction's inline
%   `time_reference` ('For', 'interaction') or for a directed relation's
%   ('For', 'directed_relation'; did2.build.directedRelation 'TimeReference'):
%
%     t = did2.build.timeValue('StartDatetime', '2019-05-02T14:30', ...
%         'StartTolerance', [60 60], 'StartSourceValue', '5/2/19 2:30pm', ...
%         'For', 'interaction');
%     obs = did2.build.statement('observation', ..., ...
%         'Fields', struct('time_reference', struct('value', t)));
%
%   Each end is ONE reading, both ends of one kind ([one reading per time]):
%   a `time` cell (seconds from the origin) or a `datetime` cell (ISO 8601
%   text as the source had it, optional named zone). Decided by Jess Haley,
%   2026-12-03 [a time's start and end are time or datetime cells]: each end
%   is a `time` cell (seconds, source_unit, source_numeric, approximate,
%   tolerance {minus, plus}) or a `datetime` cell (datetime, zone,
%   source_value, approximate, tolerance).
%
%   WRITTEN ONLY WHERE THE SCHEMA DECLARES IT. Which slots a cell may hold
%   is read from the loaded schema (did2.build.timeSlots), as
%   did2.convert.dateLeaf and the leaf-choice fields of DID-matlab #591 are:
%   on a schema whose `value.start` is a choice of the `time` and `datetime`
%   leaves the cell takes that leaf's slots; on one whose ends are the
%   bare {seconds, datetime, zone} (an interaction's inline time today) only
%   those. An option for a slot the loaded schema does not declare is an
%   error (did2:build:undeclaredTimeSlot), never dropped; ask
%   did2.build.timeSlots first to decide what to pass. With none of the
%   per-end options the value is exactly what timeReference always wrote.
%
%   Options:
%     'StartSeconds', 'EndSeconds'        seconds from the origin
%     'StartDatetime', 'EndDatetime'      ISO 8601 text as the source had it
%                                         (never padded); 'Zone' a named
%                                         zone for both
%     'StartApproximate', 'EndApproximate'
%                                         true when the end is approximate
%     'StartTolerance', 'EndTolerance'    [minus plus] seconds, both >= 0:
%                                         how much EARLIER and LATER the true
%                                         time may be. A non-zero tolerance
%                                         with no 'Approximate' given writes
%                                         approximate = true.
%     'StartSourceValue', 'EndSourceValue'
%                                         a datetime end's source text, as
%                                         the source wrote it (need not be
%                                         ISO: '5/2/19 2:30pm'); written as
%                                         `source_value`, or `source_text`
%                                         where the loaded schema has renamed
%                                         it ([three renames finished])
%     'StartSourceUnit', 'EndSourceUnit'  a seconds end's source unit, as
%                                         the schema declares it (a term
%                                         {node, name} where it is one)
%     'StartSourceNumeric', 'EndSourceNumeric'
%                                         a seconds end's number in its
%                                         source unit
%     'For'          'time_reference' (default), 'interaction' or
%                    'directed_relation' (a relation's inline time,
%                    did-schema#677): whose `value.start` / `value.end`
%                    declare the slots
%     'SchemaCache'  a did2.schema.cache (default: the shared one)
%
%   Errors: did2:build:ruleViolated (a seconds and a datetime reading
%   together, an end with no start, a zone or a source_value on a seconds
%   reading, a source unit or number on a datetime reading, a per-end option
%   for an end with no reading); did2:build:undeclaredTimeSlot (a slot the
%   loaded schema does not declare); did2:build:badTolerance.
%
%   See also did2.build.timeSlots, did2.build.timeReference,
%            did2.build.datetimeReading.

arguments
    options.StartSeconds = []
    options.EndSeconds = []
    options.StartDatetime = ''
    options.EndDatetime = ''
    options.Zone = ''
    options.StartApproximate = []
    options.EndApproximate = []
    options.StartTolerance = []
    options.EndTolerance = []
    options.StartSourceValue = ''
    options.EndSourceValue = ''
    options.StartSourceUnit = []
    options.EndSourceUnit = []
    options.StartSourceNumeric = []
    options.EndSourceNumeric = []
    options.For (1,:) char {mustBeMember(options.For, {'time_reference', 'interaction', 'directed_relation'})} = 'time_reference'
    options.SchemaCache = []
end

hasSec = ~isempty(options.StartSeconds) || ~isempty(options.EndSeconds);
hasDate = ~isempty(options.StartDatetime) || ~isempty(options.EndDatetime);
if hasSec && hasDate
    error('did2:build:ruleViolated', ...
        'One reading per time: give seconds or a datetime, not both ([one reading per time]).');
end
if (~isempty(options.EndSeconds) && isempty(options.StartSeconds)) ...
        || (~isempty(options.EndDatetime) && isempty(options.StartDatetime))
    error('did2:build:ruleViolated', 'An end needs a start; give it too.');
end
if ~isempty(options.Zone) && ~hasDate
    error('did2:build:ruleViolated', '''Zone'' belongs to a datetime reading.');
end

value = struct();
ends = {'Start', 'start'; 'End', 'end'};
for e = 1:size(ends, 1)
    opt = ends{e, 1};
    slot = ends{e, 2};
    extra = perEnd(options, opt);
    if hasSec && ~isempty(options.([opt 'Seconds']))
        c = struct('seconds', double(options.([opt 'Seconds'])));
        kind = 'seconds';
    elseif hasDate && ~isempty(options.([opt 'Datetime']))
        c = struct('datetime', char(options.([opt 'Datetime'])));
        if ~isempty(options.Zone)
            c.zone = char(options.Zone);
        end
        kind = 'datetime';
    else
        if ~isempty(extra)
            error('did2:build:ruleViolated', ...
                '''%s%s'' needs a reading at the %s; give ''%sSeconds'' or ''%sDatetime''.', ...
                opt, extra{1}, lower(opt), opt, opt);
        end
        continue;
    end
    if ~isempty(extra)
        c = addSlots(c, options, opt, kind, extra);
    end
    value.(slot) = c;
end
end

% -------------------------------------------------------------------------

function given = perEnd(options, opt)
% the per-end options given for end OPT ('Start' or 'End')
given = {};
for n = {'Approximate', 'Tolerance', 'SourceValue', 'SourceUnit', 'SourceNumeric'}
    if ~isempty(options.([opt n{1}]))
        given{end+1} = n{1}; %#ok<AGROW>
    end
end
end

function c = addSlots(c, options, opt, kind, given)
% the per-end options GIVEN for end OPT written on its cell C (a KIND
% reading), each only where the loaded schema declares that slot
own = struct('seconds', {{'SourceUnit', 'SourceNumeric'}}, ...
    'datetime', {{'SourceValue'}});
other = setdiff({'seconds', 'datetime'}, {kind});
wrong = intersect(given, own.(other{1}), 'stable');
if ~isempty(wrong)
    error('did2:build:ruleViolated', ...
        '''%s%s'' belongs to a %s reading; the %s is a %s reading.', ...
        opt, wrong{1}, other{1}, lower(opt), kind);
end
declared = did2.build.timeSlots(kind, 'For', options.For, 'End', lower(opt), ...
    'SchemaCache', options.SchemaCache);
% [three renames finished] (Decided by Jess Haley, 2026-12-28, did-schema
% did_v2_go_forward_class_audit.md): a datetime cell's source text is
% `source_value` before the rename and `source_text` after; the cell is
% written with the name the loaded schema declares (did2.schema.slotName),
% as timeSlots decides every other slot
slotOf = struct('Approximate', 'approximate', 'Tolerance', 'tolerance', ...
    'SourceValue', did2.schema.slotName('datetime', 'source_value', declared), ...
    'SourceUnit', 'source_unit', 'SourceNumeric', 'source_numeric');
for g = 1:numel(given)
    if ~any(strcmp(declared, slotOf.(given{g})))
        error('did2:build:undeclaredTimeSlot', ...
            ['''%s%s'': the loaded schema declares no `%s` on %s `value.%s` for a %s ' ...
             'reading (it declares %s); did2.build.timeSlots says which it does.'], ...
            opt, given{g}, slotOf.(given{g}), whose(options.For), lower(opt), kind, ...
            strjoin(strcat('`', declared, '`'), ', '));
    end
end
approximate = options.([opt 'Approximate']);
if ~isempty(approximate) && (~isscalar(approximate) ...
        || ~(islogical(approximate) || isnumeric(approximate)))
    error('did2:build:badOption', '''%sApproximate'' is true or false.', opt);
end
[c, approximate] = toleranceCell(c, options.([opt 'Tolerance']), approximate, [opt 'Tolerance']);
if ~isempty(approximate)
    if ~any(strcmp(declared, 'approximate'))
        % a tolerance implies approximate; a schema with tolerance but no
        % approximate would be refused here, not written half
        error('did2:build:undeclaredTimeSlot', ...
            '''%sTolerance'' implies approximate, and the loaded schema declares no `approximate` on %s `value.%s`.', ...
            opt, whose(options.For), lower(opt));
    end
    c.approximate = logical(approximate);
end
if ~isempty(options.([opt 'SourceValue']))
    c.(slotOf.SourceValue) = char(options.([opt 'SourceValue']));
end
if ~isempty(options.([opt 'SourceUnit']))
    c.source_unit = options.([opt 'SourceUnit']);
end
if ~isempty(options.([opt 'SourceNumeric']))
    c.source_numeric = double(options.([opt 'SourceNumeric']));
end
end

function w = whose(target)
if strcmp(target, 'interaction')
    w = 'the interaction''s inline `time_reference`';
elseif strcmp(target, 'directed_relation')
    w = 'the relation''s inline `time_reference`';
else
    w = '`time_reference`';
end
end
