function bench_vernier(moduleDir, sizes, iterations)
%BENCH_VERNIER Times a detection driven from Matlab through the Python bindings.
%
%   bench_vernier() renders the image of examples/bench.cpp at 512, 1024 and
%   2048 pixels and reports, per image, the time of a detection on an image
%   already held by Python, the time to hand a Matlab matrix to Python, and the
%   whole loop a Matlab user runs: matrix in, pose out.
%
%   bench_vernier(moduleDir, sizes, iterations) says where the module is, the
%   image sizes and the number of repetitions.

% This file is part of the VERNIER Library.
%
% Copyright (c) 2018-2026 CNRS, ENSMM, UMLP.

if nargin < 1 || isempty(moduleDir)
    moduleDir = fullfile(fileparts(mfilename('fullpath')), '..', 'build', 'python');
end
if nargin < 2 || isempty(sizes)
    sizes = [512 1024 2048];
end
if nargin < 3 || isempty(iterations)
    iterations = 20;
end
vernier_python(moduleDir, getenv('VERNIER_PYTHON'));

physicalPeriod = 15.0;
periodsPerImage = 16;

fprintf('| size | detection, image in Python (ms) | Matlab matrix to numpy (ms) | matrix in, pose out (ms) |\n');
fprintf('| --- | --- | --- | --- |\n');
for size = sizes
    layout = py.pyvernier.PeriodicPatternLayout(physicalPeriod, int32(33), int32(33));
    pose = py.pyvernier.Pose(0, 0, 0.1, physicalPeriod * periodsPerImage / size);
    image = layout.renderOrthographicProjection(pose, int32(size), int32(size));
    matrix = double(image);

    detector = py.pyvernier.PeriodicPatternDetector(physicalPeriod);
    detector.compute(image);                       % primes the FFT plans

    detection = time(@() detector.compute(image), iterations);
    conversion = time(@() py.numpy.array(matrix), iterations);
    loop = time(@() fullLoop(detector, matrix), iterations);

    fprintf('| %d | %.2f | %.2f | %.2f |\n', size, detection, conversion, loop);
end
end

function x = fullLoop(detector, matrix)
detector.compute(py.numpy.array(matrix));
pose = detector.get2DPose();
x = [pose.x, pose.y, pose.alpha];
end

function milliseconds = time(f, iterations)
% The best of the repetitions, as the C++ and Python benchmarks report it.
best = inf;
for k = 1:iterations
    tic;
    f();
    best = min(best, toc);
end
milliseconds = 1e3 * best;
end
