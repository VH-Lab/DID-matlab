function c = contrastSensitivityCellClass()
%CONTRASTSENSITIVITYCELLCLASS The class that declares the contrast sensitivity
%   value cell in the schema in use.
%
%   C = did2.unittest.helpers.contrastSensitivityCellClass() is
%   'contrast_sensitivity', the value kind, on a schema where
%   contrast_sensitivity_calculation takes that kind (did-schema `main` before
%   #591), and 'contrast_sensitivity_calculation' once the kind retires into
%   the calculation (Decided by Jess Haley, 2026-12-16 [contrast sensitivity
%   is its calculator's shape], did-schema did_v2_go_forward_class_audit.md;
%   Waltham-Data-Science/did-schema#591). The cell is named
%   `contrast_sensitivity` on both. For a test that edits or reads the
%   declaring class's file; schemaDeclares('contrast_sensitivity_calculation',
%   {'value', ...}) reads the cell on either schema.
[~, ~, c] = did2.schema.cache.shared().valueCellField('contrast_sensitivity_calculation');
if isempty(c)
    c = 'contrast_sensitivity';
end
end
