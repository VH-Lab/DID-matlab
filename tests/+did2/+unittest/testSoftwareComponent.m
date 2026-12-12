function tests = testSoftwareComponent
%TESTSOFTWARECOMPONENT A calculator's software is the component that ran,
%   named as its repository names it, "part of" its program at its version.
%
%   [software components are named as their repo calls them] (Decided by Jess
%   Haley, 2026-12-11, did-schema docs/plans/did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#535), amending [software is the program at
%   its version] (the same day): `software_id` points at a `software` entity
%   for the component, named as the repository names it at the version that
%   ran (the class file's path at that commit; v1 'ndi_app_stimulus_decoder'
%   is NDI-matlab's ndi.app.stimulus.decoder); it is "part of" (BFO:0000050)
%   a `software` entity for its program, which carries the version
%   (IAO:0000129). A component that is itself the program (JRCLUST) is one
%   entity with its version.
tests = functiontests(localfunctions);
end

function testTheLookupNamesTheComponentAsTheRepositoryDoes(testCase)
ndi = 'https://github.com/VH-lab/NDI-matlab';
c = did2.convert.softwareComponent('ndi_app_stimulus_decoder', ...
    '74f4bb185be30e42f9c845a1cc3a249c0366ea8e', ndi);
verifyEqual(testCase, c.program, 'NDI-matlab');
verifyEqual(testCase, c.component, 'ndi.app.stimulus.decoder');
verifyFalse(testCase, c.isProgram);
verifyTrue(testCase, c.verified, c.why);
c = did2.convert.softwareComponent('ndi_app_tuning_response', ...
    'fa67d45d0d957ce9ab3bb2e272a6799f02333996', ndi);
verifyEqual(testCase, c.component, 'ndi.app.stimulus.tuning_response');
verifyTrue(testCase, c.verified, c.why);
c = did2.convert.softwareComponent('ndi.calc.vis.hartley_calc', ...
    '7b0d5d19c779d9b75f99e21d3eda851ef8b1a8c3', 'https://github.com/VH-Lab/NDIcalc-vis-matlab');
verifyEqual(testCase, c.program, 'NDIcalc-vis-matlab');
verifyEqual(testCase, c.component, 'ndi.calc.vis.hartley_calc', 'unchanged');
verifyTrue(testCase, c.verified, c.why);
end

function testAProgramIsOneEntity(testCase)
c = did2.convert.softwareComponent('JRCLUST', '4.0.2 "Edward" (b16dc6a)', ...
    'https://github.com/JaneliaSciComp/JRCLUST');
verifyTrue(testCase, c.isProgram);
verifyEqual(testCase, c.component, 'JRCLUST');
c = did2.convert.softwareComponent('jrclust', '', '');
verifyTrue(testCase, c.isProgram, 'no url names no program');
end

function testANameTheTableDoesNotHoldIsWrittenAsGivenAndNotVerified(testCase)
c = did2.convert.softwareComponent('ndi.calc.vis.oridir_tuning', 'abc', ...
    'https://github.com/VH-Lab/NDIcalc-vis-matlab');
verifyEqual(testCase, c.component, 'ndi.calc.vis.oridir_tuning');
verifyFalse(testCase, c.verified, 'a commit the table did not read');
verifyNotEmpty(testCase, c.why);
c = did2.convert.softwareComponent('some_app', 'abc', 'https://github.com/VH-Lab/NDI-matlab');
verifyEqual(testCase, c.component, 'some_app');
verifyFalse(testCase, c.verified);
end

function testTheInverseGivesV1sName(testCase)
verifyEqual(testCase, did2.convert.softwareComponentV1Name('NDI-matlab', ...
    'ndi.app.stimulus.decoder'), 'ndi_app_stimulus_decoder');
verifyEqual(testCase, did2.convert.softwareComponentV1Name('NDIcalc-vis-matlab', ...
    'ndi.calc.vis.oridir_tuning'), 'ndi.calc.vis.oridir_tuning');
verifyEqual(testCase, did2.convert.softwareComponentV1Name('NDI-matlab', 'unknown'), 'unknown');
end

function testACalculatorIsAComponentPartOfItsProgram(testCase)
v1 = writerOutput('oridirtuning_calc');
out = did2.convert.v1_to_v2(v1, 'Validate', false, 'TargetVersion', 'did_v2');
verifyEmpty(testCase, out.quarantine);
docs = cellfun(@(d) d.toStruct(), out.migrated, 'UniformOutput', false);
leaf = [];
for k = 1:numel(docs)
    if strcmp(docs{k}.document_class.class_name, 'orientation_direction_tuning_calculation')
        leaf = docs{k};
    end
end
assertNotEmpty(testCase, leaf, 'the calculation');
swId = depOf(leaf, 'software_id');
comp = byId(docs, swId);
assertNotEmpty(testCase, comp, 'the software_id entity');
verifyEqual(testCase, char(did2.document.blockOf(comp, 'entity').name), v1.app.name);
rel = [];
for k = 1:numel(docs)
    if strcmp(docs{k}.document_class.class_name, 'directed_relation') ...
            && strcmp(depOf(docs{k}, 'child_id'), swId)
        rel = docs{k};
    end
end
assertNotEmpty(testCase, rel, 'the component is part of its program');
verifyEqual(testCase, char(did2.document.blockOf(rel, 'directed_relation').relation.node), 'BFO:0000050');
prog = byId(docs, depOf(rel, 'parent_id'));
assertNotEmpty(testCase, prog);
verifyEqual(testCase, char(did2.document.blockOf(prog, 'entity').name), 'NDIcalc-vis-matlab');
% the version is the program's
nVersion = 0;
for k = 1:numel(docs)
    d = docs{k};
    if strcmp(d.document_class.class_name, 'assertion') ...
            && strcmp(char(did2.document.blockOf(d, 'statement').variable.node), 'IAO:0000129')
        about = depOf(d, 'entity_id');
        verifyNotEqual(testCase, about, swId, 'the component states no version');
        if strcmp(about, depOf(rel, 'parent_id'))
            nVersion = nVersion + 1;
            verifyEqual(testCase, char(did2.unittest.helpers.valueCell(d).text), v1.app.version);
        end
    end
end
verifyEqual(testCase, nVersion, 1, 'one version assertion, on the program');
% and the round trip rebuilds v1's app block from the two
r = did2.convert.roundtrip.check(v1, out.migrated);
verifyEmpty(testCase, r.lost);
verifyEmpty(testCase, r.unplaced, strjoin(r.unplaced, '; '));
end

function v1 = writerOutput(cls)
here = fileparts(mfilename('fullpath'));
f = dir(fullfile(here, '..', 'fixtures', 'ndi_writer_outputs', [cls '.mock.1.json']));
v1 = jsondecode(fileread(fullfile(f(1).folder, f(1).name)));
end

function v = depOf(b, name)
v = '';
deps = did2.convert.v1read.readDependsOn(b, 'Name', ['^' name '$']);
if ~isempty(deps)
    v = char(deps(1).document_id);
end
end

function d = byId(docs, id)
d = [];
for k = 1:numel(docs)
    if strcmp(char(did2.document.idOf(docs{k})), id)
        d = docs{k};
        return;
    end
end
end
