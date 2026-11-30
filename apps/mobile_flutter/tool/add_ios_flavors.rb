# One-off migration (M228, ADR-187): add the `dev` and `prod` flavors to the
# iOS project. Kept for reference; re-running it is a no-op.
#
#   GEM_HOME=$(brew --prefix cocoapods)/libexec ruby tool/add_ios_flavors.rb
#
# * Build configurations Debug-dev … Profile-prod on the project and both
#   targets (copies of Debug/Release/Profile). Runner's new configurations take
#   their base from ios/Flutter/<Config>-<flavor>.xcconfig and drop the
#   target-level bundle id / icon so ios/config/<flavor>.xcconfig decides them.
# * The original Debug/Release/Profile (scheme `Runner`) are untouched: they
#   build the live prod app exactly as before.
# * GoogleService-Info.plist is no longer a bundled resource; a build phase
#   copies ios/config/<FLAVOR>/GoogleService-Info.plist instead.
require 'xcodeproj'

FLAVORS = %w[dev prod].freeze
BASES = %w[Debug Release Profile].freeze

project_path = File.expand_path('../ios/Runner.xcodeproj', __dir__)
project = Xcodeproj::Project.open(project_path)
runner = project.targets.find { |t| t.name == 'Runner' }
tests = project.targets.find { |t| t.name == 'RunnerTests' }
flutter_group = project.main_group.find_subpath('Flutter', false)

def config_named(list, name)
  list.build_configurations.find { |c| c.name == name }
end

def add_config(list, base, name)
  return config_named(list, name) if config_named(list, name)
  src = config_named(list, base)
  copy = list.project.new(Xcodeproj::Project::Object::XCBuildConfiguration)
  copy.name = name
  copy.build_settings = Marshal.load(Marshal.dump(src.build_settings))
  list.build_configurations << copy
  copy
end

BASES.each do |base|
  FLAVORS.each do |flavor|
    name = "#{base}-#{flavor}"
    add_config(project.build_configuration_list, base, name)
    add_config(tests.build_configuration_list, base, name)

    cfg = add_config(runner.build_configuration_list, base, name)
    path = "Flutter/#{name}.xcconfig"
    # The Flutter group has no path of its own (its files are "Flutter/x"),
    # so the reference carries the folder, like Debug.xcconfig does.
    ref = flutter_group.files.find { |f| [path, "#{name}.xcconfig"].include?(f.path) } ||
          flutter_group.new_reference(path)
    ref.name = "#{name}.xcconfig"
    ref.path = path
    ref.last_known_file_type = 'text.xcconfig'
    cfg.base_configuration_reference = ref
    %w[PRODUCT_BUNDLE_IDENTIFIER ASSETCATALOG_COMPILER_APPICON_NAME].each do |k|
      cfg.build_settings.delete(k)
    end
    raise "missing #{path}" unless File.exist?(File.join(File.dirname(project_path), path))
  end
end

# GoogleService-Info.plist: stop bundling ios/Runner/GoogleService-Info.plist.
plist_refs = project.files.select { |f| f.path == 'GoogleService-Info.plist' }
plist_refs.each do |ref|
  runner.resources_build_phase.files.select { |bf| bf.file_ref == ref }.each(&:remove_from_project)
  ref.remove_from_project
end

phase_name = 'Copy GoogleService-Info.plist'
unless runner.shell_script_build_phases.any? { |p| p.name == phase_name }
  phase = runner.new_shell_script_build_phase(phase_name)
  phase.shell_script = "/bin/sh \"${SRCROOT}/scripts/copy_google_service_info.sh\"\n"
  phase.input_paths = ['$(SRCROOT)/config/$(FLAVOR)/GoogleService-Info.plist']
  phase.output_paths = ['$(TARGET_BUILD_DIR)/$(UNLOCALIZED_RESOURCES_FOLDER_PATH)/GoogleService-Info.plist']
  # Run right after Resources so Crashlytics (later) finds the plist.
  runner.build_phases.delete(phase)
  idx = runner.build_phases.index(runner.resources_build_phase)
  runner.build_phases.insert(idx + 1, phase)
end

project.save
puts 'iOS flavors added'
