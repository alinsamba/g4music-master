test_sources = [
  'test-utils-music.vala'
]

test_sources += lib_sources
test_sources += res_sources

test_exe = executable(
  'g4music-test',
  test_sources,
  vala_args: [
    meson.project_source_root() / 'src/gst/gst-ext.vapi',
  ],
  dependencies: dependencies,
  include_directories: include_directories('../src')
)

test('g4music-test', test_exe)
