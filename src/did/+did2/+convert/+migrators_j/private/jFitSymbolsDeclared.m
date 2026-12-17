function tf = jFitSymbolsDeclared(className)
%JFITSYMBOLSDECLARED Does the schema in use declare `symbol` on CLASSNAME's fit
%   entries (`tuning_curve`, or `contrast_sensitivity_calculation`, whose cell
%   is on the `contrast_sensitivity` kind until the kind retires into it:
%   value.model_fit's
%   coefficients, constraints, independent_variables and dependent_variable)?
%
%   did-schema adds the field first (Decided by Jess Haley, 2026-12-03,
%   docs/plans/did_v2_go_forward_class_audit.md [a fit with an equation names
%   every symbol], S2; Waltham-Data-Science/did-schema#474). Until the loaded
%   schema declares it on all four lists, the tuning migrators write a fit as
%   before: coefficients and constraints named by their symbol as a label, no
%   independent or dependent variable (siblings first; jSchemaHasPath).

tf = true;
for list = {'coefficients', 'constraints', 'independent_variables', 'dependent_variable'}
    tf = tf && jSchemaHasPath(className, {'value', 'model_fit', list{1}, 'symbol'});
end
end
