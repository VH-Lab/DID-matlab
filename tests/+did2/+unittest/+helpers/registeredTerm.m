function t = registeredTerm(name)
%REGISTEREDTERM The registered term {node, name} the did2.build tests write for NAME.
%
%   T = did2.unittest.helpers.registeredTerm(NAME) returns
%   did2.build.term(NODE, NAME) for a term did-schema's term registry
%   (schemas/registry/did_v2_term_registry.json) holds, looked up by NAME,
%   ignoring case. NAME is the registry's label; T carries it exactly as the
%   registry spells it. An unknown NAME is an error, never a name-only term.
%
%   Why: a bound `variable` (a statement's, a covariate's, a condition's, a
%   method parameter's, a fit's) and a dimension's `term` are bound with
%   node_form "curie" and strength "required", so with BindingConformance
%   armed a name-only term is refused (did2:validation:bindingNodeMalformed).
%   [nested check lands before arming] (did-schema
%   docs/plans/did_v2_go_forward_class_audit.md, Waltham-Data-Science/did-schema#89):
%   step 3 is that DID's testBuild* tests write registered terms before the
%   check is armed by default.
%
%   The table is written here, not read from the loaded registry, so it does
%   not depend on which schema copy a test has loaded (several tests build on
%   a temporary copy). testBuildTermRegistry/testTheBuilderTestTermsAreRegistered
%   checks every row against the loaded registry, node and name.
%
%   Where a production writer writes the same thing, the test writes its term.
%
%   See also did2.convert.registeredTerm, did2.build.term.

arguments
    name {mustBeTextScalar}
end

rows = did2.unittest.helpers.registeredTerm_table();
names = rows(:, 2);
k = find(strcmpi(names, strtrim(char(name))), 1);
if isempty(k)
    error('did2:unittest:unregisteredTestTerm', ...
        ['registeredTerm: "%s" is not in the builder tests'' table of registered ' ...
         'terms (tests/+did2/+unittest/+helpers/registeredTerm_table.m).'], char(name));
end
t = did2.build.term(rows{k, 1}, rows{k, 2});
end
