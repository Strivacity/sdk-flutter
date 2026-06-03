#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint strivacity_flutter_ios.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'strivacity_flutter_ios'
  s.version          = '1.0.0'
  s.summary          = 'iOS implementation of the strivacity_flutter plugin.'
  s.description      = <<-DESC
iOS implementation of the strivacity_flutter plugin.
                       DESC
  s.homepage         = 'https://github.com/Strivacity/sdk-flutter'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Strivacity' => 'support@strivacity.com' }
  s.source           = { :path => '.' }
  s.source_files = 'strivacity_flutter_ios/Sources/strivacity_flutter_ios/**/*.swift'
  s.dependency 'Flutter'
  s.platform = :ios, '13.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'

  # Privacy manifest
  s.resource_bundles = {'strivacity_flutter_ios_privacy' => ['strivacity_flutter_ios/Sources/strivacity_flutter_ios/PrivacyInfo.xcprivacy']}
end
