import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
svc = '''    <service android:name="ru.kura.tracker.YaProAccessibilityService" android:exported="true"
        android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE">
      <intent-filter><action android:name="android.accessibilityservice.AccessibilityService"/></intent-filter>
      <meta-data android:name="android.accessibilityservice" android:resource="@xml/accessibility_service_config"/>
    </service>
'''
rcv = '    <receiver android:name="ru.kura.tracker.StopReceiver" android:exported="false"/>\n'
if 'YaProAccessibilityService' not in s:
    s = s.replace('</application>', svc + rcv + '  </application>', 1)
if '<queries>' not in s:
    s = s.replace('<application', '<queries><package android:name="ru.yandex.taximeter"/></queries>\n    <application', 1)
if 'POST_NOTIFICATIONS' not in s:
    s = s.replace('<application', '<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n    <uses-permission android:name="android.permission.INTERNET"/>\n    <application', 1)
import re
s = re.sub(r'android:label="[^"]*"', 'android:label="Кура Трекер"', s, count=1)
open(p, 'w', encoding='utf-8').write(s)
