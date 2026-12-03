import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Inventaris Pro — APK wrapper untuk
/// https://inventoryopname.infinityfree.me/
///
/// Situsnya satu halaman (login / daftar / reset password adalah toggle
/// JavaScript di halaman yang sama), judul "Inventaris Pro - Login & Cloud
/// GSheet", latar navy gelap #0F172A, tombol indigo. Login memakai USERNAME
/// (bukan email) + PASSWORD. Fitur setelah login (dashboard/opname/sinkron
/// Google Sheet) belum bisa diverifikasi tanpa akun — WebView ini memuat
/// situs aslinya apa adanya, jadi semua fitur itu tetap jalan lewat akun
/// pengguna sendiri.
///
/// Penting: InfinityFree memakai cookie challenge JavaScript (?i=2 -> ?i=3).
/// WebView harus mengaktifkan JavaScript + menerima/menyimpan cookie,
/// kalau tidak halaman login tidak akan pernah tampil. Jangan ganti ke
/// http fetch biasa.
///
/// Unduhan (v1.0.0+2): tombol "Export ke Excel" / "Download Template Excel"
/// di web memakai SheetJS (XLSX.writeFile) yang mengunduh lewat Blob URL.
/// Android WebView TIDAK menjalankan unduhan blob — ditekan tidak terjadi
/// apa-apa. Karena itu APK menyuntikkan hook JavaScript yang menangkap klik
/// unduhan blob, membaca isinya, lalu mengirimkannya ke Flutter lewat
/// channel InventarisDownload untuk disimpan + dibagikan ke pengguna.
///
/// Tiga perbaikan v1.0.0+3 (semua dari pembacaan kode web, bukan tebakan):
/// - Import: input file web tersembunyi (display:none) dan ditekan lewat
///   .click() programatik — pemilih file WebView tidak terbuka. Hook
///   mengganti .click() itu dengan pemilih file native (file_picker),
///   lalu mengumpankan file ke fungsi importExcel() web yang sudah ada.
/// - Cetak/PDF: web memakai window.print() dan window.open()+print() —
///   keduanya tidak jalan di WebView. Hook mengganti keduanya: data laporan
///   (dengan filter yang sama seperti Export Excel) / gambar QR dikirim ke
///   Flutter sebagai JSON, lalu dibuat PDF-nya di Flutter (package pdf)
///   dan dibagikan. Sengaja TIDAK memakai package printing: versi
///   terbarunya mendeklarasikan AGP 7.3.0 yang tidak cocok dengan Gradle
///   9.5 proyek ini, dan convertHtml-nya sudah deprecated.
/// - WhatsApp: web memakai window.open(api.whatsapp.com/send, '_blank') —
///   WebView tidak mendukung jendela baru. Hook + NavigationDelegate
///   membuka tautan itu di luar aplikasi (aplikasi WhatsApp / browser).
void main() {
  runApp(const InventarisProApp());
}

const String homeUrl = 'https://inventoryopname.infinityfree.me/';
const Color navy = Color(0xFF0F172A);
const Color indigo = Color(0xFF4F46E5);

/// Hook JavaScript yang disuntikkan ke WebView (unduhan blob, import,
/// cetak/PDF, WhatsApp). Disimpan sebagai konstanta top-level supaya test
/// bisa memvalidasi sintaksnya dengan `node --check` — PELAJARAN v+3/v+4:
/// escape `\/` di dalam string Dart DIHAPUS Dart, sehingga regex JS
/// `/...data:image\/[^\"]+.../` berubah menjadi sintaks JS yang tidak valid
/// dan SELURUH hook mati diam-diam (PDF + Import + Export mati, WhatsApp
/// selamat hanya berkat NavigationDelegate). Jangan pernah menulis regex
/// literal JS yang mengandung `/` di dalam string Dart — pakai
/// `new RegExp('...')` dengan string biasa.
const String kInventarisWebHook = '''
(function(){
  if (window.__invDownloadHooked) return;
  window.__invDownloadHooked = true;
  var origClick = HTMLAnchorElement.prototype.click;
  var origRevoke = URL.revokeObjectURL.bind(URL);
  URL.revokeObjectURL = function(){};
  HTMLAnchorElement.prototype.click = function(){
    try {
      var href = this.getAttribute('href') || '';
      var dl = this.getAttribute('download');
      if (dl && href.indexOf('blob:') === 0) {
        var name = dl;
        fetch(href).then(function(r){ return r.blob(); }).then(function(b){
          var fr = new FileReader();
          fr.onloadend = function(){
            var b64 = String(fr.result).split(',')[1];
            InventarisDownload.postMessage(JSON.stringify({filename: name, data: b64}));
          };
          fr.readAsDataURL(b);
        }).catch(function(){ origClick.call(this); });
        return;
      }
    } catch (e) {}
    return origClick.call(this);
  };
  // Import: ganti .click() pada input file tersembunyi dengan pemilih
  // file native. File yang dipilih diumpankan kembali ke importExcel().
  var fileInput = document.getElementById('excelFileInput');
  if (fileInput && !fileInput.__invHooked) {
    fileInput.__invHooked = true;
    fileInput.click = function(){ InventarisImport.postMessage('pick'); };
  }
  window.__invImportBytes = function(name, b64){
    var bin = atob(b64);
    var arr = new Uint8Array(bin.length);
    for (var i = 0; i < bin.length; i++) arr[i] = bin.charCodeAt(i);
    var file = new File([arr], name, {type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'});
    importExcel({target: {files: [file]}});
  };
  // Cetak/PDF: window.print() tidak jalan di WebView — kirim data laporan
  // (dengan filter yang sama seperti Export Excel) ke Flutter sebagai JSON.
  window.print = function(){
    var dataToExport = items.filter(function(item){
      if (currentReportType === 'maintenance') return item.formMode === 'maintenance';
      return item.formMode !== 'maintenance';
    });
    if (currentUser && currentUser.role === 'user' && currentUser.username) {
      dataToExport = dataToExport.filter(function(item){
        return item.createdBy && item.createdBy.toLowerCase() === currentUser.username.toLowerCase();
      });
    }
    if (selectedPtFilter !== 'ALL') {
      dataToExport = dataToExport.filter(function(item){ return (item.companyName ? item.companyName.trim() : 'Umum') === selectedPtFilter; });
    }
    if (selectedBranchFilter !== 'ALL') {
      dataToExport = dataToExport.filter(function(item){ return (item.branch ? item.branch.trim() : 'Pusat') === selectedBranchFilter; });
    }
    InventarisPrint.postMessage('REPORT:' + JSON.stringify({
      title: document.getElementById('tableHeaderTitle').innerText,
      items: dataToExport
    }));
  };
  // window.open: WebView tidak mendukung jendela baru. Dua pemakaian di
  // web ini ditangani terpisah — WhatsApp dibuka di luar aplikasi,
  // jendela kosong (label QR) dipalsukan supaya print-nya tertangkap.
  window.open = function(url, target){
    if (url && url.indexOf('api.whatsapp.com') !== -1) {
      InventarisOpen.postMessage(url);
      return null;
    }
    var w = { _html: '',
      document: { write: function(s){ w._html += s; }, close: function(){} },
      focus: function(){},
      print: function(){
        var m = w._html.match(new RegExp('src="(data:image/[^"]+)"'));
        var t = w._html.match(new RegExp('<b>([^<]*)</b>'));
        InventarisPrint.postMessage('QR:' + JSON.stringify({img: m ? m[1] : '', text: t ? t[1] : ''}));
      },
      close: function(){} };
    return w;
  };
})();''';


class InventarisProApp extends StatelessWidget {
  const InventarisProApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Inventaris Pro',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: indigo,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: navy,
        appBarTheme: const AppBarTheme(
          backgroundColor: navy,
          foregroundColor: Colors.white,
        ),
        useMaterial3: true,
      ),
      home: const InventarisProPage(),
    );
  }
}

class InventarisProPage extends StatefulWidget {
  const InventarisProPage({super.key});

  @override
  State<InventarisProPage> createState() => _InventarisProPageState();
}

class _InventarisProPageState extends State<InventarisProPage> {
  late final WebViewController _controller;
  bool _loading = true;
  bool _loadFailed = false;
  String _failMessage = '';
  String _currentUrl = homeUrl;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(navy)
      ..enableZoom(true)
      ..addJavaScriptChannel(
        'InventarisDownload',
        onMessageReceived: (message) => _saveDownload(message.message),
      )
      ..addJavaScriptChannel(
        'InventarisImport',
        onMessageReceived: (_) => _pickAndImport(),
      )
      ..addJavaScriptChannel(
        'InventarisOpen',
        onMessageReceived: (message) => _openExternal(message.message),
      )
      ..addJavaScriptChannel(
        'InventarisPrint',
        onMessageReceived: (message) => _handlePrint(message.message),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final url = request.url;
            // Jaring pengaman WhatsApp: tautan wa.me / api.whatsapp.com /
            // whatsapp:// selalu dibuka di luar aplikasi.
            if (url.startsWith('whatsapp://') ||
                url.contains('api.whatsapp.com/send') ||
                url.contains('wa.me/')) {
              _openExternal(url);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onPageStarted: (_) {
            setState(() {
              _loading = true;
              _loadFailed = false;
            });
          },
          onPageFinished: (_) async {
            await _injectDownloadHook();
            setState(() => _loading = false);
          },
          onUrlChange: (change) {
            if (change.url != null) _currentUrl = change.url!;
          },
          onWebResourceError: (error) {
            // Error utama saja yang ditampilkan sebagai layar offline;
            // error sub-resource (gambar/dll) tidak memblokir halaman.
            if (error.isForMainFrame ?? false) {
              setState(() {
                _loading = false;
                _loadFailed = true;
                _failMessage = error.description;
              });
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(homeUrl));
  }

  Future<void> _reload() async {
    setState(() {
      _loadFailed = false;
      _loading = true;
    });
    await _controller.reload();
  }

  Future<void> _openInBrowser() async {
    await launchUrl(Uri.parse(_currentUrl),
        mode: LaunchMode.externalApplication);
  }

  /// Menangkap unduhan file dari web (SheetJS/XLSX.writeFile). WebView
  /// Android tidak bisa mengunduh Blob URL, jadi hook ini mencegat klik
  /// pada anchor blob, membaca isinya sebagai base64, lalu mengirimkannya
  /// ke Flutter lewat channel InventarisDownload. revokeObjectURL dibuat
  /// no-op supaya blob tidak dihapus sebelum sempat dibaca.
  Future<void> _injectDownloadHook() async {
    const hook = kInventarisWebHook;
    try {
      await _controller.runJavaScript(hook);
    } catch (_) {
      // Hook gagal disuntikkan — halaman web tetap jalan, hanya unduhan
      // yang tetap tidak berfungsi seperti sebelumnya.
    }
  }

  Future<void> _saveDownload(String payload) async {
    try {
      final decoded = jsonDecode(payload) as Map<String, dynamic>;
      final filename = (decoded['filename'] as String? ?? 'Inventaris.xlsx')
          .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final bytes = base64Decode(decoded['data'] as String? ?? '');
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$filename');
      await file.writeAsBytes(bytes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('File $filename siap — pilih tempat menyimpan')),
      );
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'File $filename dari Inventaris Pro',
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal menyimpan file unduhan')),
      );
    }
  }

  /// Import Excel native: buka pemilih file HP, lalu umpankan isi file ke
  /// fungsi importExcel() web yang sudah ada (membaca SheetJS + menyimpan
  /// tiap baris ke cloud seperti biasa).
  Future<void> _pickAndImport() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls', 'csv'],
        withData: true,
      );
      final picked = result?.files.single;
      final bytes = picked?.bytes;
      if (picked == null || bytes == null) return;
      final b64 = base64Encode(bytes);
      final name = jsonEncode(picked.name);
      await _controller.runJavaScript(
        'window.__invImportBytes($name, \'$b64\');',
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal memilih file Excel')),
      );
    }
  }

  Future<void> _openExternal(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Cetak/PDF: terima data laporan / label QR dari web sebagai JSON,
  /// buat PDF-nya di Flutter, lalu bagikan ke pengguna.
  Future<void> _handlePrint(String payload) async {
    try {
      final isQr = payload.startsWith('QR:');
      final jsonStr = payload.substring(isQr ? 3 : 7);
      final data = jsonDecode(jsonStr) as Map<String, dynamic>;
      final doc = pw.Document();
      String filename;
      if (isQr) {
        filename = 'Label_QR_Aset.pdf';
        final imgData = (data['img'] as String? ?? '');
        final imgB64 = imgData.contains(',')
            ? imgData.split(',').last
            : imgData;
        final text = (data['text'] as String? ?? '').trim();
        doc.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            build: (_) => pw.Center(
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Text(
                    'Label QR Code Aset',
                    style: pw.TextStyle(
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 24),
                  if (imgB64.isNotEmpty)
                    pw.Image(
                      pw.MemoryImage(base64Decode(imgB64)),
                      width: 220,
                      height: 220,
                    ),
                  pw.SizedBox(height: 16),
                  pw.Text(
                    text,
                    style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      } else {
        filename = 'Laporan_Inventaris.pdf';
        final title = (data['title'] as String? ?? 'Laporan Inventaris')
            .trim();
        final rawItems = (data['items'] as List?) ?? [];
        if (rawItems.isEmpty) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Tidak ada data untuk dicetak pada tampilan ini'),
            ),
          );
          return;
        }
        // Kolom + urutan sama persis seperti Export ke Excel di web.
        const headers = [
          'Nama PT',
          'Branch',
          'No. Aset',
          'No. SN',
          'Nama Barang',
          'Lokasi',
          'GPS',
          'Kondisi',
          'Mode',
          'Tindakan',
          'Biaya',
          'Catatan',
          'Pembuat',
        ];
        String cell(Map<String, dynamic> item, String key) {
          final value = item[key];
          if (value == null) return '';
          return value.toString();
        }

        final rows = rawItems.map<List<String>>((raw) {
          final item = raw as Map<String, dynamic>;
          return [
            cell(item, 'companyName'),
            cell(item, 'branch'),
            cell(item, 'assetNumber'),
            cell(item, 'serialNumber'),
            cell(item, 'itemName'),
            cell(item, 'itemType'),
            cell(item, 'gpsLocation'),
            cell(item, 'itemCondition'),
            cell(item, 'formMode'),
            cell(item, 'maintenanceAction'),
            cell(item, 'maintenanceCost'),
            cell(item, 'itemNote'),
            cell(item, 'createdBy'),
          ];
        }).toList();
        final now = DateTime.now();
        final dateStr =
            '${now.day}/${now.month}/${now.year} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
        final indigo = PdfColor.fromHex('#4F46E5');
        doc.addPage(
          pw.MultiPage(
            pageFormat: PdfPageFormat.a4.landscape,
            margin: const pw.EdgeInsets.all(20),
            header: (context) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  title,
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  'Inventaris Pro — dicetak $dateStr',
                  style: const pw.TextStyle(fontSize: 9),
                ),
                pw.SizedBox(height: 8),
              ],
            ),
            build: (_) => [
              pw.TableHelper.fromTextArray(
                headers: headers,
                data: rows,
                headerStyle: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 7.5,
                  color: PdfColors.white,
                ),
                headerDecoration: pw.BoxDecoration(color: indigo),
                cellStyle: const pw.TextStyle(fontSize: 7),
                cellPadding: const pw.EdgeInsets.all(3),
              ),
            ],
          ),
        );
      }
      final bytes = await doc.save();
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$filename');
      await file.writeAsBytes(bytes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('File $filename siap — pilih tempat menyimpan')),
      );
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'File $filename dari Inventaris Pro',
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal membuat PDF')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        // Tombol back Android: mundur di riwayat web dulu, baru keluar app.
        if (await _controller.canGoBack()) {
          await _controller.goBack();
        } else {
          if (context.mounted) Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Row(
            children: [
              Icon(Icons.inventory_2, size: 22),
              SizedBox(width: 8),
              Text('Inventaris Pro'),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.home),
              tooltip: 'Beranda',
              onPressed: () => _controller.loadRequest(Uri.parse(homeUrl)),
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Muat ulang',
              onPressed: _reload,
            ),
            IconButton(
              icon: const Icon(Icons.open_in_browser),
              tooltip: 'Buka di browser',
              onPressed: _openInBrowser,
            ),
          ],
        ),
        body: Stack(
          children: [
            WebViewWidget(controller: _controller),
            if (_loading)
              const LinearProgressIndicator(
                backgroundColor: navy,
                color: indigo,
              ),
            if (_loadFailed)
              _OfflineCard(
                message: _failMessage,
                onRetry: _reload,
                onOpenBrowser: _openInBrowser,
              ),
          ],
        ),
      ),
    );
  }
}

class _OfflineCard extends StatelessWidget {
  const _OfflineCard({
    required this.message,
    required this.onRetry,
    required this.onOpenBrowser,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onOpenBrowser;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: navy,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48, color: indigo),
              const SizedBox(height: 12),
              const Text(
                'Situs tidak dapat dimuat',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'Periksa koneksi internet, lalu coba lagi. Login dan data '
                'tetap tersimpan di situsnya, bukan di APK ini.',
                textAlign: TextAlign.center,
              ),
              if (message.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  message,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Coba Lagi'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: onOpenBrowser,
                child: const Text('Buka di Browser'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
