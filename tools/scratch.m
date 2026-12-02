%SCRATCH Ad-hoc MATLAB probe, run by .github/workflows/matlab-scratch.yml.
%
%   PROBE 13: THE OLD OCTAVE FWHH THE d015cbc WRITER GIVES THE MOCK CURVE
%   ([old octave fwhh carried], Jess Haley, 2026-12-01; did-schema#436).
%   NDIcalc-vis-matlab d015cbc's oridir_vectorindexes set
%   vi.fwhh = vis.oridir.index.compute_bandwidth(tuneangles, tuneresps)
%   (log2(high/low) through compute_halfwidth, no Period), and
%   ndi.calc.vis.oridir_tuning wrote it as vector.fwhh with no half points.
%   Run here on the stored curve of
%   tests/+did2/fixtures/ndi_writer_outputs/oridirtuning_calc.mock.1.json
%   (a direction curve, max angle > 180, so tuneangles = angles), printed
%   with %.17g; testRawV1RoundTripTuningResults testTheOldOctaveFwhhIsCarried
%   uses the value. (Probe 12, the 8d95413 half-height values, is in git
%   history.)

calcDir = fullfile(tempdir, 'NDIcalc-vis-matlab');
if ~isfolder(calcDir)
    [st, out] = system(['git clone -q https://github.com/VH-Lab/NDIcalc-vis-matlab.git "' calcDir '"']);
    fprintf('clone: %d %s\n', st, out);
end
[st, out] = system(['git -C "' calcDir '" checkout -q d015cbcd66541f75ccf30888707a64259e1bffbe && git -C "' calcDir '" rev-parse HEAD']);
fprintf('NDIcalc-vis-matlab at: %d %s\n', st, out);
addpath(calcDir);
m = jsondecode(fileread(fullfile('tests', '+did2', 'fixtures', 'ndi_writer_outputs', ...
    'oridirtuning_calc.mock.1.json')));
tc = m.orientation_direction_tuning.tuning_curve;
angles = tc.direction(:)';
resp = tc.mean(:)';
fprintf('max(angles) = %g (direction curve when > 180)\n', max(angles));
if max(angles) <= 180
    tuneangles = [angles angles+180];
    tuneresps = [resp resp];
else
    tuneangles = angles;
    tuneresps = resp;
end
fw = vis.oridir.index.compute_bandwidth(tuneangles, tuneresps);
[lo, mx, hi] = vis.oridir.index.compute_halfwidth(tuneangles, tuneresps);
fprintf('\n==== PROBE 13 VERDICT ====\n');
fprintf('  d015cbc vector.fwhh  %.17g\n', fw);
fprintf('  (compute_halfwidth low %.17g max %.17g high %.17g)\n', lo, mx, hi);
