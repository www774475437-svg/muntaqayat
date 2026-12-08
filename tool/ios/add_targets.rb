# Adds the home-screen widgets and the Apple Watch app to the iPhone project that `flutter create` made.
# Run on GitHub (macOS) after patch_ios.py. Uses the xcodeproj library that comes with CocoaPods.
require 'xcodeproj'
require 'fileutils'

BUNDLE = 'com.muntaqayat.muntaqayat'
TEAM = '373H2CNKHF'
SIGN = ENV['SIGN'] == '1'
root = File.expand_path('../..', __dir__)
ios = File.join(root, 'ios')
proj = Xcodeproj::Project.open(File.join(ios, 'Runner.xcodeproj'))
runner = proj.targets.find { |t| t.name == 'Runner' }

# the sources, beside Runner
%w[VerseWidget MuntaqayatWatch].each do |d|
  FileUtils.mkdir_p(File.join(ios, d))
  Dir[File.join(__dir__, d, '*')].each { |f| FileUtils.cp(f, File.join(ios, d)) }
  FileUtils.cp(File.join(root, 'assets/fonts/Amiri-Regular.ttf'), File.join(ios, d))
end
FileUtils.cp(File.join(__dir__, 'WatchBridge.swift'), File.join(ios, 'Runner'))

gen = proj.files.find { |f| f.path.to_s.end_with?('Generated.xcconfig') } ||
      proj.main_group.find_subpath('Flutter', true).new_reference('Generated.xcconfig')

def settings(t, gen, extra)
  t.build_configurations.each do |c|
    c.base_configuration_reference = gen
    s = c.build_settings
    s['MARKETING_VERSION'] = '$(FLUTTER_BUILD_NAME)'
    s['CURRENT_PROJECT_VERSION'] = '$(FLUTTER_BUILD_NUMBER)'
    s['SWIFT_VERSION'] = '5.0'
    s['DEVELOPMENT_TEAM'] = TEAM
    s['GENERATE_INFOPLIST_FILE'] = 'NO'
    s['ENABLE_BITCODE'] = 'NO'
    s['CODE_SIGN_STYLE'] = SIGN ? 'Manual' : 'Automatic'
    s.merge!(extra)
  end
end

def add_sources(proj, t, dir, files)
  g = proj.main_group.find_subpath(dir, true)
  g.set_source_tree('<group>')
  g.set_path(dir)
  files.each do |f|
    ref = g.files.find { |x| x.path == f } || g.new_reference(f)
    if f.end_with?('.swift')
      t.add_file_references([ref])
    elsif f.end_with?('.ttf')
      t.add_resources([ref])
    end
  end
end

unless proj.targets.any? { |t| t.name == 'VerseWidget' }
  # --- widgets (home screen and lock screen)
  w = proj.new_target(:app_extension, 'VerseWidget', :ios, '15.0')
  add_sources(proj, w, 'VerseWidget', ['VerseWidget.swift', 'Info.plist', 'Amiri-Regular.ttf'])
  w.add_system_framework('WidgetKit')
  w.add_system_framework('SwiftUI')
  Xcodeproj::Plist.write_to_path({'com.apple.security.application-groups' => ["group.#{BUNDLE}"]}, File.join(ios, 'VerseWidget/VerseWidget.entitlements'))
  settings(w, gen, {
    'PRODUCT_BUNDLE_IDENTIFIER' => "#{BUNDLE}.VerseWidget",
    'PRODUCT_NAME' => 'VerseWidget',
    'INFOPLIST_FILE' => 'VerseWidget/Info.plist',
    'CODE_SIGN_ENTITLEMENTS' => 'VerseWidget/VerseWidget.entitlements',
    'IPHONEOS_DEPLOYMENT_TARGET' => '15.0',
    'TARGETED_DEVICE_FAMILY' => '1',
    'SKIP_INSTALL' => 'YES',
    'LD_RUNPATH_SEARCH_PATHS' => '$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks',
    'APPLICATION_EXTENSION_API_ONLY' => 'YES',
  }.merge(SIGN ? {'PROVISIONING_PROFILE_SPECIFIER' => 'Muntaqayat Widget', 'CODE_SIGN_IDENTITY' => 'Apple Distribution'} : {}))

  # --- the watch app (one target, watchOS 9 and later). Its folder bears its name: Flutter looks for it
  # there to see that the phone app has a watch companion and build it for the watch.
  a = proj.new_target(:application, 'MuntaqayatWatch', :watchos, '9.0')
  add_sources(proj, a, 'MuntaqayatWatch', ['MuntaqayatWatchApp.swift', 'Info.plist', 'Amiri-Regular.ttf'])
  # the watch's icon, from the app's own (the App Store refuses a watch app without one)
  assets = File.join(ios, 'MuntaqayatWatch/Assets.xcassets')
  FileUtils.mkdir_p("#{assets}/AppIcon.appiconset")
  File.write("#{assets}/Contents.json", '{"info":{"author":"xcode","version":1}}')
  File.write("#{assets}/AppIcon.appiconset/Contents.json",
             '{"images":[{"filename":"icon.png","idiom":"universal","platform":"watchos","size":"1024x1024"}],"info":{"author":"xcode","version":1}}')
  src = File.join(ios, 'Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png')
  src = File.join(root, 'tool/launcher/main_icon.png') unless File.exist?(src)
  system('sips', '-s', 'format', 'png', '-z', '1024', '1024', src, '--out', "#{assets}/AppIcon.appiconset/icon.png") || raise('watch icon not made')
  wg = proj.main_group.find_subpath('MuntaqayatWatch', false)
  a.add_resources([wg.new_reference('Assets.xcassets')])
  settings(a, gen, {
    'PRODUCT_BUNDLE_IDENTIFIER' => "#{BUNDLE}.watchkitapp",
    'PRODUCT_NAME' => 'MuntaqayatWatch',
    'INFOPLIST_FILE' => 'MuntaqayatWatch/Info.plist',
    'INFOPLIST_KEY_WKCompanionAppBundleIdentifier' => BUNDLE,
    'SDKROOT' => 'watchos',
    'SUPPORTED_PLATFORMS' => 'watchos watchsimulator',
    'WATCHOS_DEPLOYMENT_TARGET' => '9.0',
    'TARGETED_DEVICE_FAMILY' => '4',
    'SKIP_INSTALL' => 'YES',
    'ASSETCATALOG_COMPILER_APPICON_NAME' => 'AppIcon',
    'ALLOW_TARGET_PLATFORM_SPECIALIZATION' => 'NO',
    'LD_RUNPATH_SEARCH_PATHS' => '$(inherited) @executable_path/Frameworks',
  }.merge(SIGN ? {'PROVISIONING_PROFILE_SPECIFIER' => 'Muntaqayat Watch', 'CODE_SIGN_IDENTITY' => 'Apple Distribution'} : {}))

  # --- the phone app carries both, and sends the verses to the watch
  runner.add_dependency(w)
  runner.add_dependency(a)
  bridge = proj.main_group.find_subpath('Runner', false).new_reference('WatchBridge.swift')
  runner.add_file_references([bridge])

  ext = proj.new(Xcodeproj::Project::Object::PBXCopyFilesBuildPhase)
  ext.name = 'Embed Foundation Extensions'
  ext.symbol_dst_subfolder_spec = :plug_ins
  ext.dst_path = ''
  ext.add_file_reference(w.product_reference).settings = {'ATTRIBUTES' => ['RemoveHeadersOnCopy']}

  watch = proj.new(Xcodeproj::Project::Object::PBXCopyFilesBuildPhase)
  watch.name = 'Embed Watch Content'
  watch.symbol_dst_subfolder_spec = :products_directory
  watch.dst_path = '$(CONTENTS_FOLDER_PATH)/Watch'
  watch.add_file_reference(a.product_reference).settings = {'ATTRIBUTES' => ['RemoveHeadersOnCopy']}

  # before Flutter's own scripts («Thin Binary»), or Xcode finds a cycle
  at = runner.build_phases.index { |p| p.is_a?(Xcodeproj::Project::Object::PBXFrameworksBuildPhase) } || 0
  runner.build_phases.insert(at + 1, ext)
  runner.build_phases.insert(at + 2, watch)
end

# the phone app joins the shared box (only in a signed build whose profile carries it)
ent = File.join(ios, 'Runner/Runner.entitlements')
e = File.exist?(ent) ? Xcodeproj::Plist.read_from_path(ent) : {}
e['com.apple.security.application-groups'] = ["group.#{BUNDLE}"]
Xcodeproj::Plist.write_to_path(e, ent)

proj.save

# the App Store file carries the three profiles
if SIGN
  Xcodeproj::Plist.write_to_path({
    'method' => 'app-store-connect', 'teamID' => TEAM, 'signingStyle' => 'manual', 'uploadSymbols' => true,
    'provisioningProfiles' => {BUNDLE => 'Muntaqayat App Store', "#{BUNDLE}.VerseWidget" => 'Muntaqayat Widget', "#{BUNDLE}.watchkitapp" => 'Muntaqayat Watch'},
  }, File.join(ios, 'ExportOptions.plist'))
end

# start the bridge to the watch when the app starts
d = File.join(ios, 'Runner/AppDelegate.swift')
s = File.read(d)
unless s.include?('WatchBridge')
  s.sub!(/(\n\s*)(return super\.application\(application, didFinishLaunchingWithOptions)/, "\\1WatchBridge.shared.start()\\1\\2")
  File.write(d, s)
end
puts 'Widgets and watch app added' + (s.include?('WatchBridge') ? '' : ' (bridge NOT started)')
