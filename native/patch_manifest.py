import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
svc = '''    <service android:name="ru.kura.tracker.YaProAccessibilityService" android:exported="true"
        android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE">
      <intent-filter><action android:name="android.accessibilityservice.AccessibilityService"/></intent-filter>
      <meta-data android:name="android.accessibilityservice" android:resource="@xml/accessibility_service_config"/>
    </service>
'''
if 'YaProAccessibilityService' not in s:
    s = s.replace('</application>', svc + '  </application>', 1)
open(p, 'w', encoding='utf-8').write(s)
