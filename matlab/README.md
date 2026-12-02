# VERNIER from Matlab

Matlab runs Python, so the [Python bindings](../python/README.md) are the Matlab
bindings too: every class of `pyvernier` is reachable as `py.pyvernier.<class>`,
with the same methods and arguments. Nothing Matlab-specific is maintained
beyond this page, a helper that points Matlab at the module, a test and an
example.

```matlab
vernier_python('/path/to/vernier/build/python')            % once per session

image = py.pyvernier.readImage('megarenaPatternImage_12bits_9um.jpg');
detector = py.pyvernier.MegarenaPatternDetector(9, int32(12));   % physical period (um), code size (bits)
detector.compute(image);
if detector.patternFound()
    pose = detector.get2DPose();
    fprintf('%s\n', char(py.repr(pose)));                 % or pose.x, pose.y, pose.alpha
end
```

## Setup

1. Build the module: `make pyvernier` in the build directory (see the Python
   README for the requirements). It lands in `build/python`, next to the images
   of the examples.
2. Matlab must run a Python the module was built for, with NumPy installed. If
   Matlab's default Python is not that one, select it once per session, before
   anything else uses Python:

   ```matlab
   pyenv('Version', '/usr/bin/python3');
   ```

   The releases of Python each Matlab release accepts are listed by MathWorks
   under "Versions of Python Compatible with MATLAB".
3. Make the module importable: `vernier_python(moduleDir)` adds its directory to
   the Python path, or `vernier_python(moduleDir, python)` does step 2 too.

## Using the bindings

- **Images.** The detectors take 2-D `float64` NumPy arrays in [0, 1].
  `py.pyvernier.readImage(filename)` returns one straight from a file. A Matlab
  matrix goes through `py.numpy.array(image)`, with `double(image) / 255` first
  for 8-bit images and a conversion to grayscale for RGB ones. Both sides store
  a matrix the same way, so no transposition is involved.
- **Integers.** Python wants integers where the C++ API has `int` arguments:
  pass `int32(12)` for a code size, `int32(512)` for a size in pixels. Matlab
  would otherwise send a float, which the bindings refuse.
- **Results.** Poses come back as `py.pyvernier.Pose` objects with `x, y, z,
  alpha, beta, gamma, pixelSize` as doubles and `char(py.repr(pose))` as text.
  The markers of stamp and HP code detectors are a Python dict keyed by id:
  `cell(py.list(detector.markers.keys()))` lists the ids,
  `detector.get2DPose(int32(id))` or `detector.markers.get(int32(id))` gives
  a pose.
- **Errors.** Errors raised by the library are Matlab errors carrying the
  Python message.
- **Layouts.** Rendering and exporting patterns work the same way, e.g.
  `py.pyvernier.PeriodicPatternLayout(15, int32(31), int32(31))`, which is how
  the tests make their images.
- **Static methods.** The `py.` syntax does not reach them. Run the Python
  statement instead:

  ```matlab
  layout = pyrun(["import pyvernier", "layout = pyvernier.Layout.loadFromJSON(f)"], "layout", f='megarenaPattern.json');
  ```

[vernier_example.m](vernier_example.m) walks through a camera image, an image
read by `imread`, HP code markers and a rendered pattern.

## In-process or out-of-process

Matlab runs Python in its own process by default. The library then loads into
Matlab, which costs nothing per call but exposes the clashes between the
libraries Matlab ships and the system ones (see below). Alternatively Matlab
can run Python in a separate process:

```matlab
pyenv('ExecutionMode', 'OutOfProcess');
```

Nothing then collides, at the price of a copy of each image across processes
and a longer round trip per call: a few milliseconds per detection at 512 by
512, more than the detection itself with the CUDA backend, less with the CPU
one. Use it when the in-process mode fails to load the module, or when calls
are rare.

## Performance

In-process, a call costs tens of microseconds and `py.numpy.array` copies the
image once, a few milliseconds for a 512 by 512 image, which is small against
the 25 ms of a CPU detection of that size. Reading the images with
`py.pyvernier.readImage` avoids the copy altogether. Live loops at camera rates
are fine in-process; with the CUDA backend the Matlab side becomes the limit,
as with any binding.

## Tests

```bash
cd matlab && matlab -batch test_vernier
```

The tests render their images through the layouts and also check the camera
images of the examples against the poses the C++ library estimates. The GitHub
workflow runs them with Matlab and the system Python on Linux, Windows and macOS
(the `matlab` job).

## Troubleshooting

- `pyenv` refuses the interpreter: Matlab needs a Python built with its shared
  library (the default on Linux and for the python.org installers), of a version
  the Matlab release supports.
- `ModuleNotFoundError: No module named 'pyvernier'`: the module directory is
  not on the Python path (`vernier_python`), or the module was built for
  another Python than the one Matlab runs (`pyenv().Executable`).
- On Linux, Matlab loads its own copies of common libraries (libstdc++,
  libcurl, libxml2, ...) before the system ones, and importing the module fails
  with a message such as `version 'CURL_OPENSSL_4' not found` when the module
  or a dependency of OpenCV needs a symbol Matlab's copy lacks.
  `matlab_preload.sh` finds those libraries, and only those, since preloading
  the others would break Matlab itself:

  ```bash
  LD_PRELOAD=$(./matlab_preload.sh ../build/python/pyvernier.cpython-312-x86_64-linux-gnu.so /usr/local/MATLAB/R2026a) matlab
  ```

  The `matlab` job of the GitHub workflow does the same. The out-of-process
  mode avoids the problem altogether.
- On macOS, Matlab aborts with `OMP: Error #15` when the module or the Homebrew
  OpenCV behind it brings a second OpenMP runtime. Start Matlab with
  `KMP_DUPLICATE_LIB_OK=TRUE` in its environment, as the workflow does, or run
  Python out of process.
- On Windows, Python does not look for the DLLs a module needs on the `PATH`
  (`ImportError: DLL load failed while importing pyvernier`). `vernier_python`
  registers every directory of the `PATH` holding OpenCV DLLs with
  `py.os.add_dll_directory`; do the same for an OpenCV installed elsewhere.
