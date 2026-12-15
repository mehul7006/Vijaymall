import 'dart:js_interop';

import 'package:web/web.dart' as web;

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

/// Opens a small window holding [text] in a fixed-width font sized for the
/// paper ([width] 32 = 58 mm, 48 = 80 mm) and starts the browser print dialog.
/// Returns false when the browser blocked the window.
bool printText(String text, {int width = 32, String title = 'Receipt'}) {
  try {
    final w = web.window.open('', '_blank');
    if (w == null) return false;
    final mm = width >= 48 ? 80 : 58;
    final html = '<!doctype html><html><head><meta charset="utf-8">'
        '<title>${_esc(title)}</title>'
        '<style>@page{size:${mm}mm auto;margin:2mm}'
        'html,body{margin:0;padding:0;background:#fff;color:#000}'
        'pre{font:bold 12px/1.35 "Courier New",monospace;margin:0;padding:4px;'
        'white-space:pre;width:${width}ch}</style></head>'
        '<body><pre>${_esc(text)}</pre>'
        '<script>window.onload=function(){window.focus();window.print();};'
        '</script></body></html>';
    w.document.open();
    w.document.write(html.toJS);
    w.document.close();
    return true;
  } catch (_) {
    return false;
  }
}

/// Prints [text] through a hidden frame inside this page instead of a new
/// window, so it also works when no click started it (the automatic payment
/// slip after a sale: browsers block pop-up windows then, not the print
/// dialog). Returns false when the browser refused.
bool printTextInPage(String text, {int width = 32, String title = 'Receipt'}) {
  final mm = width >= 48 ? 80 : 58;
  return _printFrame('<!doctype html><html><head><meta charset="utf-8">'
      '<title>${_esc(title)}</title>'
      '<style>@page{size:${mm}mm auto;margin:2mm}'
      'html,body{margin:0;padding:0;background:#fff;color:#000}'
      'pre{font:bold 12px/1.35 "Courier New",monospace;margin:0;padding:4px;'
      'white-space:pre;width:${width}ch}</style></head>'
      '<body><pre>${_esc(text)}</pre>'
      '<script>window.onload=function(){window.focus();window.print();$_giveBack};'
      '</script></body></html>');
}

/// Prints the drawn bill ([svg], as wide as the printer reaches) on a page
/// exactly as long as the bill, through a hidden frame of this page.
bool printBillInPage(String svg,
    {required double paperMm,
    required double widthMm,
    required double heightMm,
    String title = 'Bill'}) {
  final left = (paperMm - widthMm) / 2;
  return _printFrame('<!doctype html><html><head><meta charset="utf-8">'
      '<title>${_esc(title)}</title><style>'
      // PCs without Cambria get Caladea: the same letter widths
      '@font-face{font-family:Caladea;font-weight:400;src:url(assets/assets/fonts/Caladea-Regular.ttf)}'
      '@font-face{font-family:Caladea;font-weight:700;src:url(assets/assets/fonts/Caladea-Bold.ttf)}'
      '@page{size:${paperMm}mm ${(heightMm + 6).ceil()}mm;margin:0}'
      'html,body{margin:0;padding:0;background:#fff}'
      'svg{display:block;margin:2mm 0 0 ${left}mm}</style></head>'
      '<body>$svg<script>window.onload=function(){'
      'Promise.all([document.fonts.load("700 12px Caladea"),document.fonts.load("400 12px Caladea")])'
      '.catch(function(){}).then(function(){window.focus();window.print();$_giveBack});};'
      '</script></body></html>');
}

/// Gives the keyboard back to the page after the print window: otherwise the
/// next barcode scan is typed into the hidden frame and lost.
const _giveBack = 'try{var a=parent.document.activeElement;'
    'if(a&&a.id==="vsm-print-frame")a.blur();parent.focus();}catch(e){}';

/// Loads [html] (which starts the print dialog itself) in a hidden frame.
bool _printFrame(String html) {
  try {
    final old = web.document.getElementById('vsm-print-frame');
    old?.remove();
    final frame = web.document.createElement('iframe') as web.HTMLIFrameElement;
    frame.id = 'vsm-print-frame';
    frame.style.position = 'fixed';
    frame.style.right = '0';
    frame.style.bottom = '0';
    frame.style.width = '0';
    frame.style.height = '0';
    frame.style.border = '0';
    frame.srcdoc = html.toJS;
    web.document.body?.append(frame);
    return true;
  } catch (_) {
    return false;
  }
}
