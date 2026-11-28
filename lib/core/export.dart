import 'dates.dart';
import 'orders.dart';

String _rub(int kop) => (kop / 100).toStringAsFixed(2).replaceAll('.', ',');
String _csv(String s) => s.contains(';') || s.contains('"') || s.contains('\n') ? '"${s.replaceAll('"', '""')}"' : s;
String serviceName(String s) => s == 'food' ? 'Яндекс Еда' : 'Яндекс Доставка';

/// CSV заказов в колонках листа «Заказы» (разделитель — «;»).
String ordersCsv(List<OrderItem> items) {
  final b = StringBuffer('Дата;Сервис;Начало;Конец;км;Доход;Коэффициент;Район;ID заказа\n');
  for (final o in items) {
    b.writeln([
      ruDate(parseIso(o.date)), serviceName(o.service), o.start ?? '', o.end, o.km == null ? '' : '${o.km}'.replaceAll('.', ','),
      _rub(o.amount), o.coef == 0 ? '' : _rub(o.coef), o.district ?? '', o.number ?? o.key,
    ].map(_csv).join(';'));
  }
  return b.toString();
}

/// Строки для Apps Script: колонки A,C,D,E,G,H,I,J,L,M,N (ТЗ 8.5).
List<Map<String, dynamic>> sheetRows(List<OrderItem> items) => [
      for (final o in items)
        {
          'date': ruDate(parseIso(o.date)),
          'service': serviceName(o.service),
          'start': o.start ?? '',
          'end': o.end,
          'km': o.km,
          'income': o.amount / 100,
          'coef': o.coef == 0 ? '' : o.coef / 100,
          'target': '',
          'district': o.district ?? '',
          'comment': '',
          'id': o.number ?? o.key,
        }
    ];

const appsScript = r'''
const SHEET = 'Заказы';
const FIRST = 5, LAST = 1004;

function doPost(e) {
  const rows = JSON.parse(e.postData.contents).rows || [];
  const sh = SpreadsheetApp.getActive().getSheetByName(SHEET);
  const ids = new Set(sh.getRange('N' + FIRST + ':N' + LAST).getValues().flat().map(String));
  const colA = sh.getRange('A' + FIRST + ':A' + LAST).getValues().flat();
  let added = 0, skipped = 0;
  for (const r of rows) {
    if (ids.has(String(r.id))) { skipped++; continue; }
    const i = colA.findIndex(v => v === '' || v === null);
    if (i < 0) break;
    const row = FIRST + i;
    sh.getRange('A' + row).setValue(r.date);
    sh.getRange('C' + row).setValue(r.service);
    sh.getRange('D' + row).setValue(r.start);
    sh.getRange('E' + row).setValue(r.end);
    sh.getRange('G' + row).setValue(r.km === null ? '' : r.km);
    sh.getRange('H' + row).setValue(r.income);
    sh.getRange('I' + row).setValue(r.coef);
    sh.getRange('J' + row).setValue(r.target);
    sh.getRange('L' + row).setValue(r.district);
    sh.getRange('M' + row).setValue(r.comment);
    sh.getRange('N' + row).setValue(String(r.id));
    colA[i] = r.date; ids.add(String(r.id)); added++;
  }
  return ContentService.createTextOutput(JSON.stringify({added: added, skipped: skipped}))
    .setMimeType(ContentService.MimeType.JSON);
}
''';
