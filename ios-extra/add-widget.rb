# Adds the widget to the Xcode project that `npx cap add ios` makes: the app's own Swift files
# (widget bridge, main view controller), the App Group entitlements, and a WidgetKit extension
# target embedded in the app. Run from the repository root after `npx cap sync ios`:
#   ruby ios-extra/add-widget.rb <widget bundle id> <version> <build number>
require 'xcodeproj'
require 'fileutils'

widget_id, version, build = ARGV
project_path = 'ios/App/App.xcodeproj'
FileUtils.cp(Dir['ios-extra/App/*'], 'ios/App/App/')
FileUtils.mkdir_p('ios/App/CreativeFlowWidget')
FileUtils.cp(Dir['ios-extra/CreativeFlowWidget/*'], 'ios/App/CreativeFlowWidget/')

# The storyboard starts the app with our view controller, which registers the widget bridge.
sb = 'ios/App/App/Base.lproj/Main.storyboard'
text = File.read(sb)
text = text.sub(/customClass="CAPBridgeViewController" customModule="Capacitor"/, 'customClass="MainViewController" customModule="App" customModuleProvider="target"')
raise 'Main.storyboard: bridge view controller not found' unless text.include?('customClass="MainViewController"')
File.write(sb, text)

project = Xcodeproj::Project.open(project_path)
app = project.targets.find { |t| t.name == 'App' } or raise 'No App target'
app_group = project.main_group.find_subpath('App', false) or raise 'No App group'
%w[CFWidgetPlugin.swift MainViewController.swift].each do |f|
  ref = app_group.files.find { |r| r.path == f } || app_group.new_reference(f)
  app.add_file_references([ref]) unless app.source_build_phase.files_references.include?(ref)
end
app_group.new_reference('App.entitlements') unless app_group.files.any? { |r| r.path == 'App.entitlements' }
app.build_configurations.each { |c| c.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'App/App.entitlements' }

ext = project.new_target(:app_extension, 'CreativeFlowWidget', :ios, '17.0', nil, :swift)
group = project.main_group.new_group('CreativeFlowWidget', 'CreativeFlowWidget')
ext.add_file_references([group.new_reference('CreativeFlowWidget.swift')])
group.new_reference('Info.plist')
group.new_reference('CreativeFlowWidget.entitlements')
ext.add_system_framework(%w[WidgetKit SwiftUI])
ext.build_configurations.each do |c|
  s = c.build_settings
  s['PRODUCT_BUNDLE_IDENTIFIER'] = widget_id
  s['PRODUCT_NAME'] = 'CreativeFlowWidget'
  s['INFOPLIST_FILE'] = 'CreativeFlowWidget/Info.plist'
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['CODE_SIGN_ENTITLEMENTS'] = 'CreativeFlowWidget/CreativeFlowWidget.entitlements'
  s['SWIFT_VERSION'] = '5.0'
  s['TARGETED_DEVICE_FAMILY'] = '1'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  s['MARKETING_VERSION'] = version
  s['CURRENT_PROJECT_VERSION'] = build
  s['SKIP_INSTALL'] = 'YES'
  s['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
  s['ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME'] = ''
  s['ASSETCATALOG_COMPILER_WIDGET_BACKGROUND_COLOR_NAME'] = ''
end

app.add_dependency(ext)
embed = app.copy_files_build_phases.find { |p| p.name == 'Embed Foundation Extensions' } || app.new_copy_files_build_phase('Embed Foundation Extensions')
embed.symbol_dst_subfolder_spec = :plug_ins
embed.add_file_reference(ext.product_reference, true).settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
project.save
puts "Widget target added (#{widget_id}, #{version} (#{build}))"
