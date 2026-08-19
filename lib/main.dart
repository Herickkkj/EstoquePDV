import 'dart:io';
import 'dart:typed_data';
import 'package:excel_community/excel_community.dart' hide Border;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DB.i.database;
  runApp(const EstoqueApp());
}

String fmt(num v) {
  final d=v.toDouble();
  if ((d-d.round()).abs()<.000001) return d.round().toString();
  return d.toStringAsFixed(3).replaceAll(RegExp(r'0+$'),'').replaceAll(RegExp(r'\.$'),'').replaceAll('.',',');
}

class DB {
  DB._();
  static final i=DB._();
  Database? _db;

  Future<Database> get database async {
    _db ??= await openDatabase(path.join(await getDatabasesPath(),'estoque.db'),version:2,onCreate:(db,v) async {
      await db.execute('CREATE TABLE produtos(codigo TEXT PRIMARY KEY,nome TEXT,estoque_pdv REAL,estoque_total REAL,codigo_barras TEXT,unidade TEXT,grupo TEXT)');
      await db.execute('CREATE TABLE inventarios(id INTEGER PRIMARY KEY AUTOINCREMENT,iniciado_em TEXT,finalizado_em TEXT,status TEXT)');
      await db.execute('CREATE TABLE itens(inventario_id INTEGER,codigo TEXT,quantidade REAL,contado_em TEXT,PRIMARY KEY(inventario_id,codigo))');
      await db.execute('CREATE TABLE app_meta(chave TEXT PRIMARY KEY,valor TEXT)');
    },onUpgrade:(db,oldVersion,newVersion) async {
      if(oldVersion < 2){
        await db.execute('CREATE TABLE IF NOT EXISTS app_meta(chave TEXT PRIMARY KEY,valor TEXT)');
        await db.insert('app_meta',{'chave':'schema_version','valor':'2'},conflictAlgorithm:ConflictAlgorithm.replace);
      }
    });
    return _db!;
  }

  Future<int?> aberto() async {
    final d=await database;
    final r=await d.query('inventarios',where:'status=?',whereArgs:['ABERTO'],orderBy:'id DESC',limit:1);
    return r.isEmpty?null:r.first['id'] as int;
  }

  Future<int> nova() async {
    final d=await database;
    final a=await aberto();
    if(a!=null)return a;
    return d.insert('inventarios',{'iniciado_em':DateTime.now().toIso8601String(),'status':'ABERTO'});
  }

  Future<void> finalizar(int id) async {
    final d=await database;
    await d.update('inventarios',{'status':'FINALIZADO','finalizado_em':DateTime.now().toIso8601String()},where:'id=?',whereArgs:[id]);
  }

  Future<void> importar(List<Map<String,dynamic>> produtos) async {
    final d=await database; final b=d.batch();
    for(final x in produtos){b.insert('produtos',x,conflictAlgorithm:ConflictAlgorithm.replace);}
    await b.commit(noResult:true);
  }

  Future<int> total() async {
    final d=await database;
    final r=await d.rawQuery('SELECT COUNT(*) t FROM produtos');
    return (r.first['t'] as int?)??0;
  }

  Future<Map<String,dynamic>?> produto(String valor) async {
    final d=await database;
    final r=await d.rawQuery('SELECT * FROM produtos WHERE codigo_barras=? OR codigo=? LIMIT 1',[valor,valor]);
    return r.isEmpty?null:r.first;
  }

  Future<List<Map<String,dynamic>>> buscar(String termo) async {
    final d=await database; final t='%$termo%';
    return d.rawQuery('SELECT * FROM produtos WHERE nome LIKE ? OR codigo LIKE ? OR codigo_barras LIKE ? ORDER BY nome LIMIT 100',[t,t,t]);
  }

  Future<void> contar(int inv,String codigo,double qtd) async {
    final d=await database;
    await d.insert('itens',{'inventario_id':inv,'codigo':codigo,'quantidade':qtd,'contado_em':DateTime.now().toIso8601String()},conflictAlgorithm:ConflictAlgorithm.replace);
  }

  Future<double?> qtd(int inv,String codigo) async {
    final d=await database;
    final r=await d.query('itens',columns:['quantidade'],where:'inventario_id=? AND codigo=?',whereArgs:[inv,codigo],limit:1);
    return r.isEmpty?null:(r.first['quantidade'] as num).toDouble();
  }

  Future<List<Map<String,dynamic>>> linhas(int inv) async {
    final d=await database;
    return d.rawQuery('SELECT p.*,i.quantidade FROM produtos p LEFT JOIN itens i ON i.codigo=p.codigo AND i.inventario_id=? ORDER BY p.nome',[inv]);
  }

  Future<File> criarBackup() async {
    final d=await database;
    try{await d.rawQuery('PRAGMA wal_checkpoint(FULL)');}catch(_){}
    final temp=await getTemporaryDirectory();
    final agora=DateTime.now();
    String dois(int v)=>v.toString().padLeft(2,'0');
    final nome='estoque_backup_${agora.year}${dois(agora.month)}${dois(agora.day)}_${dois(agora.hour)}${dois(agora.minute)}${dois(agora.second)}.db';
    return File(d.path).copy(path.join(temp.path,nome));
  }

  Future<List<Map<String,dynamic>>> historico() async {
    final d=await database;
    return d.query('inventarios',orderBy:'id DESC');
  }
}

class EstoqueApp extends StatelessWidget {
  const EstoqueApp({super.key});
  @override
  Widget build(BuildContext context)=>MaterialApp(
    debugShowCheckedModeBanner:false,
    title:'Estoque Mobile',
    theme:ThemeData(colorScheme:ColorScheme.fromSeed(seedColor:Colors.blueGrey),useMaterial3:true),
    home:const Home(),
  );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState()=>_HomeState();
}

class _HomeState extends State<Home> {
  int? inv; int total=0,contados=0,ok=0,falta=0,sobra=0;

  @override
  void initState(){super.initState();refresh();}

  Future<void> refresh() async {
    final a=await DB.i.aberto(); final t=await DB.i.total();
    var c=0,o=0,f=0,s=0;
    if(a!=null){
      for(final r in await DB.i.linhas(a)){
        if(r['quantidade']==null)continue;
        c++;
        final dif=(r['quantidade'] as num).toDouble()-(r['estoque_pdv'] as num).toDouble();
        if(dif.abs()<.000001)o++; else if(dif<0)f++; else s++;
      }
    }
    if(!mounted)return;
    setState((){inv=a;total=t;contados=c;ok=o;falta=f;sobra=s;});
  }

  Future<void> importarPlanilha() async {
    try{
      final file=await FilePicker.pickFile(type:FileType.custom,allowedExtensions:['xls','xlsx']);
      if(file==null)return;
      final Uint8List bytes=await file.readAsBytes();
      final excel=Excel.decodeBytes(bytes);
      if(excel.tables.isEmpty)throw Exception('Planilha vazia.');
      final sheet=excel.tables.values.first;
      final headers=<String,int>{};
      for(var i=0;i<sheet.rows.first.length;i++){
        final v=(sheet.rows.first[i]?.value?.toString()??'').trim().toLowerCase();
        if(v.isNotEmpty)headers[v]=i;
      }
      int? col(String x)=>headers[x.toLowerCase()];
      final ic=col('cod'),inn=col('nome'),ip=col('estoque pdv'),it=col('estoque total');
      final ib=col('codigo de barras')??col('código de barras');
      final iu=col('uni')??col('unidade'),ig=col('grupo'),ity=col('tipo');
      if([ic,inn,ip,it].contains(null))throw Exception('Faltam colunas obrigatórias.');
      String txt(List<Data?> r,int? i)=>i==null||i>=r.length?'':(r[i]?.value?.toString()??'').trim();
      double n(List<Data?> r,int? i)=>double.tryParse(txt(r,i).replaceAll(',','.'))??0;
      final produtos=<Map<String,dynamic>>[];
      for(final r in sheet.rows.skip(1)){
        var codigo=txt(r,ic); final nome=txt(r,inn); final tipo=txt(r,ity).toUpperCase();
        if(codigo.endsWith('.0'))codigo=codigo.substring(0,codigo.length-2);
        if(codigo.isEmpty||nome.isEmpty||(tipo.isNotEmpty&&tipo!='PRODUTO'))continue;
        var barras=txt(r,ib); if(barras.endsWith('.0'))barras=barras.substring(0,barras.length-2);
        produtos.add({'codigo':codigo,'nome':nome,'estoque_pdv':n(r,ip),'estoque_total':n(r,it),'codigo_barras':barras,'unidade':txt(r,iu),'grupo':txt(r,ig)});
      }
      await DB.i.importar(produtos); await refresh();
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('${produtos.length} produtos importados.')));
    }catch(e){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Erro: $e')));
    }
  }

  Future<void> finalizar() async {
    if(inv==null)return;
    final id=inv!;
    await DB.i.finalizar(id); await refresh();
    if(mounted)await Navigator.push(context,MaterialPageRoute(builder:(_)=>Relatorio(inv:id)));
  }

  Future<void> exportarBackup() async {
    try{
      final arquivo=await DB.i.criarBackup();
      await SharePlus.instance.share(
        ShareParams(
          files:[XFile(arquivo.path)],
          text:'Backup do Estoque Mobile',
          title:'Backup do Estoque Mobile',
        ),
      );
    }catch(e){
      if(mounted){
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content:Text('Erro ao criar backup: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context){
    final pend=total-contados; final pct=total==0?0:(contados/total*100).round();
    return Scaffold(
      appBar:AppBar(title:const Text('Estoque Mobile V2'),actions:[
        IconButton(icon:const Icon(Icons.history),onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const Historico())))
      ]),
      body:RefreshIndicator(
        onRefresh:refresh,
        child:ListView(padding:const EdgeInsets.all(16),children:[
          Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(inv==null?'Nenhum inventário aberto':'Inventário #$inv',style:Theme.of(context).textTheme.titleMedium),
            const SizedBox(height:8),
            Text('$contados / $total ($pct%)',style:Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height:8),
            LinearProgressIndicator(value:total==0?0:contados/total),
          ]))),
          const SizedBox(height:8),
          Wrap(spacing:8,runSpacing:8,children:[
            Chip(label:Text('Corretos: $ok')),
            Chip(label:Text('Faltando: $falta')),
            Chip(label:Text('Sobrando: $sobra')),
            Chip(label:Text('Pendentes: $pend')),
          ]),
          const SizedBox(height:18),
          if(inv==null)
            FilledButton.icon(onPressed:total==0?null:() async {await DB.i.nova();await refresh();},icon:const Icon(Icons.play_arrow),label:const Padding(padding:EdgeInsets.all(14),child:Text('NOVA CONTAGEM')))
          else ...[
            FilledButton.icon(onPressed:() async {await Navigator.push(context,MaterialPageRoute(builder:(_)=>Scanner(inv:inv!)));await refresh();},icon:const Icon(Icons.qr_code_scanner),label:const Padding(padding:EdgeInsets.all(14),child:Text('ABRIR SCANNER'))),
            const SizedBox(height:8),
            OutlinedButton.icon(onPressed:() async {await Navigator.push(context,MaterialPageRoute(builder:(_)=>Busca(inv:inv!)));await refresh();},icon:const Icon(Icons.search),label:const Text('BUSCAR PRODUTO')),
            const SizedBox(height:8),
            OutlinedButton(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>Relatorio(inv:inv!,aberto:true))),child:const Text('VER ANDAMENTO')),
            const SizedBox(height:8),
            OutlinedButton(onPressed:finalizar,child:const Text('FINALIZAR CONTAGEM')),
          ],
          const SizedBox(height:18),
          OutlinedButton.icon(onPressed:importarPlanilha,icon:const Icon(Icons.file_open),label:const Text('IMPORTAR .XLS / .XLSX')),
          const SizedBox(height:8),
          OutlinedButton.icon(onPressed:exportarBackup,icon:const Icon(Icons.backup_outlined),label:const Text('EXPORTAR BACKUP')),
        ]),
      ),
    );
  }
}

class Scanner extends StatefulWidget {
  final int inv;
  const Scanner({super.key,required this.inv});
  @override
  State<Scanner> createState()=>_ScannerState();
}

class _ScannerState extends State<Scanner> {
  final ctrl=MobileScannerController(
    detectionSpeed:DetectionSpeed.noDuplicates,
    autoZoom:true,
    formats:const [BarcodeFormat.ean8,BarcodeFormat.ean13,BarcodeFormat.upcA,BarcodeFormat.upcE,BarcodeFormat.code128,BarcodeFormat.code39,BarcodeFormat.code93,BarcodeFormat.itf],
  );
  bool busy=false;
  bool unitario=false;

  Future<void> detect(BarcodeCapture cap) async {
    if(busy||cap.barcodes.isEmpty)return;
    final value=cap.barcodes.first.rawValue?.trim();
    if(value==null||value.isEmpty)return;
    busy=true;
    final produto=await DB.i.produto(value);
    if(!mounted)return;
    if(produto==null){
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Código $value não encontrado.')));
      busy=false;
      return;
    }

    if(unitario){
      final atual=await DB.i.qtd(widget.inv,produto['codigo'])??0;
      await DB.i.contar(widget.inv,produto['codigo'],atual+1);
      if(mounted){
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(duration:const Duration(milliseconds:850),content:Text('${produto['nome']}  →  ${fmt(atual+1)}'))
        );
      }
      await Future.delayed(const Duration(milliseconds:900));
      busy=false;
      return;
    }

    await ctrl.stop();
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>Contagem(inv:widget.inv,produto:produto)));
    busy=false;
    if(mounted)await ctrl.start();
  }

  @override
  void dispose(){ctrl.dispose();super.dispose();}

  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Scanner'),actions:[
      IconButton(onPressed:ctrl.toggleTorch,icon:const Icon(Icons.flashlight_on))
    ]),
    body:Stack(children:[
      MobileScanner(controller:ctrl,onDetect:detect),
      Center(child:Container(width:MediaQuery.of(context).size.width*.86,height:150,decoration:BoxDecoration(
        border:Border.all(color:Colors.white,width:3),borderRadius:BorderRadius.circular(16)
      ))),
      Positioned(left:14,right:14,bottom:24,child:Card(color:Colors.black87,child:Padding(
        padding:const EdgeInsets.all(12),
        child:Column(children:[
          const Text('Aponte para o código de barras',style:TextStyle(color:Colors.white,fontSize:16)),
          SwitchListTile(
            value:unitario,
            activeThumbColor:Colors.white,
            title:const Text('Modo Unitário +1',style:TextStyle(color:Colors.white)),
            subtitle:const Text('Cada leitura soma uma unidade',style:TextStyle(color:Colors.white70)),
            onChanged:(v)=>setState(()=>unitario=v),
          ),
        ]),
      )))
    ]),
  );
}

class Busca extends StatefulWidget {
  final int inv;
  const Busca({super.key,required this.inv});
  @override
  State<Busca> createState()=>_BuscaState();
}

class _BuscaState extends State<Busca> {
  List<Map<String,dynamic>> resultados=[];

  Future<void> pesquisar(String value) async {
    if(value.trim().isEmpty){setState(()=>resultados=[]);return;}
    final r=await DB.i.buscar(value.trim());
    if(mounted)setState(()=>resultados=r);
  }

  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Buscar produto')),
    body:Column(children:[
      Padding(padding:const EdgeInsets.all(12),child:TextField(
        autofocus:true,onChanged:pesquisar,
        decoration:const InputDecoration(labelText:'Nome, código ou código de barras',prefixIcon:Icon(Icons.search),border:OutlineInputBorder()),
      )),
      Expanded(child:ListView.separated(
        itemCount:resultados.length,
        separatorBuilder:(_,__)=>const Divider(height:1),
        itemBuilder:(_,i){
          final x=resultados[i];
          return ListTile(
            title:Text(x['nome']),
            subtitle:Text('${x['codigo']} • ${x['grupo']??''}'),
            trailing:const Icon(Icons.chevron_right),
            onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>Contagem(inv:widget.inv,produto:x))),
          );
        },
      ))
    ]),
  );
}

class Contagem extends StatefulWidget {
  final int inv;
  final Map<String,dynamic> produto;
  const Contagem({super.key,required this.inv,required this.produto});
  @override
  State<Contagem> createState()=>_ContagemState();
}

class _ContagemState extends State<Contagem> {
  final q=TextEditingController();
  double? anterior;
  bool salvo=false;
  double? dif;

  @override
  void initState(){super.initState();load();}

  Future<void> load() async {
    final x=await DB.i.qtd(widget.inv,widget.produto['codigo']);
    if(!mounted)return;
    setState((){anterior=x;if(x!=null)q.text=fmt(x);});
  }

  Future<void> salvar() async {
    final x=double.tryParse(q.text.replaceAll(',','.'));
    if(x==null||x<0)return;

    if(anterior!=null&&(anterior!-x).abs()>.000001){
      final ok=await showDialog<bool>(context:context,builder:(_)=>AlertDialog(
        title:const Text('Produto já contado'),
        content:Text('Quantidade anterior: ${fmt(anterior!)}\nNova quantidade: ${fmt(x)}\n\nDeseja alterar?'),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('Cancelar')),
          FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('Alterar')),
        ],
      ));
      if(ok!=true)return;
    }

    await DB.i.contar(widget.inv,widget.produto['codigo'],x);
    final pdv=(widget.produto['estoque_pdv'] as num).toDouble();
    setState((){anterior=x;salvo=true;dif=x-pdv;});
  }

  String status()=>dif!.abs()<.000001?'CORRETO':(dif!<0?'FALTANDO':'SOBRANDO');

  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Contagem')),
    body:ListView(padding:const EdgeInsets.all(18),children:[
      Text(widget.produto['nome'],style:Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height:6),
      Text('Código: ${widget.produto['codigo']} • ${widget.produto['grupo']??''} • ${widget.produto['unidade']??''}'),
      if(anterior!=null&&!salvo)Padding(padding:const EdgeInsets.only(top:12),child:Chip(label:Text('Já contado: ${fmt(anterior!)}'))),
      const SizedBox(height:24),
      TextField(controller:q,autofocus:true,keyboardType:const TextInputType.numberWithOptions(decimal:true),textInputAction:TextInputAction.done,onSubmitted:(_)=>salvar(),style:const TextStyle(fontSize:30),decoration:const InputDecoration(labelText:'Quantidade encontrada',border:OutlineInputBorder())),
      const SizedBox(height:12),
      FilledButton(onPressed:salvar,child:const Padding(padding:EdgeInsets.all(14),child:Text('CONFIRMAR'))),
      if(!salvo)const Padding(padding:EdgeInsets.all(12),child:Text('O Estoque PDV fica oculto até confirmar.',textAlign:TextAlign.center)),
      if(salvo)...[
        const SizedBox(height:16),
        Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(children:[
          Text(status(),style:Theme.of(context).textTheme.headlineMedium),
          Text('PDV: ${fmt(widget.produto['estoque_pdv'])}'),
          Text('Diferença: ${dif!>0?'+':''}${fmt(dif!)}'),
        ]))),
        FilledButton.icon(onPressed:()=>Navigator.pop(context),icon:const Icon(Icons.qr_code_scanner),label:const Text('PRÓXIMO PRODUTO')),
      ]
    ]),
  );
}

class Relatorio extends StatefulWidget {
  final int inv;
  final bool aberto;
  const Relatorio({super.key,required this.inv,this.aberto=false});
  @override
  State<Relatorio> createState()=>_RelatorioState();
}

class _RelatorioState extends State<Relatorio> {
  List<Map<String,dynamic>> rows=[];
  String filtro='DIVERGÊNCIAS';

  @override
  void initState(){super.initState();load();}

  Future<void> load() async {
    final r=await DB.i.linhas(widget.inv);
    if(mounted)setState(()=>rows=r);
  }

  String st(Map<String,dynamic> r){
    if(r['quantidade']==null)return 'NÃO CONTADO';
    final d=(r['quantidade'] as num).toDouble()-(r['estoque_pdv'] as num).toDouble();
    if(d.abs()<.000001)return 'CORRETO';
    return d<0?'FALTANDO':'SOBRANDO';
  }

  bool show(Map<String,dynamic> r){
    final s=st(r);
    if(filtro=='TODOS')return true;
    if(filtro=='DIVERGÊNCIAS')return s=='FALTANDO'||s=='SOBRANDO';
    return s==filtro;
  }

  @override
  Widget build(BuildContext context){
    final corretos=rows.where((r)=>st(r)=='CORRETO').length;
    final faltando=rows.where((r)=>st(r)=='FALTANDO').length;
    final sobrando=rows.where((r)=>st(r)=='SOBRANDO').length;
    final pendentes=rows.where((r)=>st(r)=='NÃO CONTADO').length;
    final filtrados=rows.where(show).toList();

    return Scaffold(
      appBar:AppBar(title:Text(widget.aberto?'Andamento':'Mapa final')),
      body:Column(children:[
        Padding(padding:const EdgeInsets.fromLTRB(8,6,8,0),child:Wrap(spacing:6,runSpacing:6,children:[
          Chip(label:Text('Corretos $corretos')),
          Chip(label:Text('Faltando $faltando')),
          Chip(label:Text('Sobrando $sobrando')),
          Chip(label:Text('Pendentes $pendentes')),
        ])),
        SizedBox(height:56,child:ListView(scrollDirection:Axis.horizontal,children:[
          for(final x in const ['DIVERGÊNCIAS','FALTANDO','SOBRANDO','NÃO CONTADO','CORRETO','TODOS'])
            Padding(padding:const EdgeInsets.all(4),child:ChoiceChip(label:Text(x),selected:filtro==x,onSelected:(_)=>setState(()=>filtro=x)))
        ])),
        Expanded(child:filtrados.isEmpty?const Center(child:Text('Nenhum produto neste filtro.')):ListView.separated(
          itemCount:filtrados.length,
          separatorBuilder:(_,__)=>const Divider(height:1),
          itemBuilder:(_,i){
            final r=filtrados[i], s=st(r), qtd=r['quantidade'];
            final pdv=(r['estoque_pdv'] as num).toDouble();
            final d=qtd==null?null:(qtd as num).toDouble()-pdv;
            return ListTile(
              title:Text(r['nome']),
              subtitle:Text('PDV ${fmt(pdv)} • Contado ${qtd==null?'—':fmt(qtd)} • Dif. ${d==null?'—':'${d>0?'+':''}${fmt(d)}'}'),
              trailing:Text(s,style:const TextStyle(fontWeight:FontWeight.bold)),
            );
          },
        ))
      ]),
    );
  }
}

class Historico extends StatefulWidget {
  const Historico({super.key});
  @override
  State<Historico> createState()=>_HistoricoState();
}

class _HistoricoState extends State<Historico> {
  List<Map<String,dynamic>> h=[];
  @override
  void initState(){super.initState();load();}
  Future<void> load() async {
    final r=await DB.i.historico();
    if(mounted)setState(()=>h=r);
  }

  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Histórico')),
    body:h.isEmpty?const Center(child:Text('Nenhum inventário ainda.')):ListView.separated(
      itemCount:h.length,
      separatorBuilder:(_,__)=>const Divider(height:1),
      itemBuilder:(_,i){
        final x=h[i];
        return ListTile(
          title:Text('Inventário #${x['id']}'),
          subtitle:Text('${x['status']} • ${x['iniciado_em']}'),
          trailing:const Icon(Icons.chevron_right),
          onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>Relatorio(inv:x['id'],aberto:x['status']=='ABERTO'))),
        );
      },
    ),
  );
}
