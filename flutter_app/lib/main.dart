import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geocoding/geocoding.dart';

final storage = FlutterSecureStorage();
const API_BASE = "http://localhost:8000";

void main() => runApp(MyApp());

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(debugShowCheckedModeBanner: false, home: LoginPage());
  }
}

class LoginPage extends StatefulWidget {
  @override
  _LoginPageState createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final userCtl = TextEditingController();
  final passCtl = TextEditingController();
  bool loading = false;

  void login() async {
    setState(() => loading = true);
    final resp = await http.post(Uri.parse("$API_BASE/auth/login"),
        headers: {"Content-Type": "application/x-www-form-urlencoded"},
        body: {"username": userCtl.text, "password": passCtl.text});
    setState(() => loading = false);

    if (resp.statusCode == 200) {
      final token = jsonDecode(resp.body)["access_token"];
      await storage.write(key: "token", value: token);
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => PaquetesPage()));
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Login failed")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("Login")),
      body: Padding(
        padding: EdgeInsets.all(16),
        child: Column(children: [
          TextField(controller: userCtl, decoration: InputDecoration(labelText: "Usuario")),
          TextField(controller: passCtl, decoration: InputDecoration(labelText: "Contraseña"), obscureText: true),
          SizedBox(height: 12),
          ElevatedButton(
              onPressed: login,
              child: loading ? CircularProgressIndicator() : Text("Entrar"))
        ]),
      ),
    );
  }
}

class PaquetesPage extends StatefulWidget {
  @override
  _PaquetesPageState createState() => _PaquetesPageState();
}

class _PaquetesPageState extends State<PaquetesPage> {
  List paquetes = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    fetch();
  }

  fetch() async {
    final token = await storage.read(key: "token");
    final resp = await http.get(Uri.parse("$API_BASE/paquetes/assigned"),
        headers: {"authorization": "Bearer $token"});
    if (resp.statusCode == 200) {
      setState(() => paquetes = jsonDecode(resp.body));
    }
    setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(title: Text("Paquetes")),
        body: loading
            ? Center(child: CircularProgressIndicator())
            : ListView.builder(
                itemCount: paquetes.length,
                itemBuilder: (_, i) {
                  final p = paquetes[i];
                  return ListTile(
                      title: Text(p["package_id"]),
                      subtitle: Text(p["direccion"]),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => EntregaPage(paquete: p))));
                }));
  }
}

class EntregaPage extends StatefulWidget {
  final Map paquete;
  EntregaPage({required this.paquete});

  @override
  _EntregaPageState createState() => _EntregaPageState();
}

class _EntregaPageState extends State<EntregaPage> {
  XFile? imagenPick;
  Position? pos;
  Uint8List? imagenBytes;
  bool sending = false;
  LatLng? coords;
  bool loadingMap = true;

  Future pickImage() async {
    final picked =
        await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 70);

    if (picked != null) {
      imagenPick = picked;

      if (kIsWeb) imagenBytes = await picked.readAsBytes();

      setState(() {});
    }
  }

  Future getLocation() async {
    bool enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Servicio de ubicación desactivado.")));
      return;
    }

    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.deniedForever) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Permiso de GPS denegado permanentemente.")));
      return;
    }

    pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high);
    setState(() {});
  }

  Future loadMap() async {
    try {
      List<Location> result =
          await locationFromAddress(widget.paquete['direccion']);
      coords = LatLng(result[0].latitude, result[0].longitude);
    } catch (e) {}
    setState(() => loadingMap = false);
  }

  Future submit() async {
    if (imagenPick == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Toma la foto primero.")));
      return;
    }

    if (pos == null) {
      await getLocation();
      if (pos == null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("No se pudo obtener GPS.")));
        return;
      }
    }

    setState(() => sending = true);

    final token = await storage.read(key: "token");
    var req = http.MultipartRequest(
        'POST', Uri.parse("$API_BASE/entrega/complete"));

    req.headers['authorization'] = 'Bearer $token';

    req.fields['paquete_id'] = widget.paquete['id'].toString();
    req.fields['gps_lat'] = pos!.latitude.toString();
    req.fields['gps_lng'] = pos!.longitude.toString();

    if (kIsWeb) {
      req.files.add(http.MultipartFile.fromBytes(
        'foto',
        imagenBytes!,
        filename: 'foto_web.png',
      ));
    } else {
      req.files.add(await http.MultipartFile.fromPath(
        'foto',
        imagenPick!.path,
      ));
    }

    final streamed = await req.send();
    final resp = await http.Response.fromStream(streamed);

    setState(() => sending = false);

    if (resp.statusCode == 200) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Entrega registrada")));
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error al registrar: ${resp.statusCode}")));
    }
  }

  @override
  void initState() {
    super.initState();
    loadMap();
  }

  @override
  Widget build(BuildContext context) {
    String gpsStatus = pos == null
        ? "GPS no obtenido"
        : "GPS OK: ${pos!.latitude.toStringAsFixed(4)}, ${pos!.longitude.toStringAsFixed(4)}";

    return Scaffold(
      appBar: AppBar(title: Text("Entrega - ${widget.paquete['package_id']}")),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child:
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text("Dirección:", style: TextStyle(fontWeight: FontWeight.bold)),
                  Text(widget.paquete['direccion']),
                  SizedBox(height: 8),
                  Text("Destinatario:", style: TextStyle(fontWeight: FontWeight.bold)),
                  Text(widget.paquete['destinatario'] ?? 'N/A'),
                ]),
              ),
            ),

            SizedBox(height: 20),

            SizedBox(
              height: 250,
              child: loadingMap || coords == null
                  ? Center(child: CircularProgressIndicator())
                  : GoogleMap(
                      initialCameraPosition:
                          CameraPosition(target: coords!, zoom: 17),
                      markers: {
                        Marker(
                            markerId: MarkerId("destino"), position: coords!)
                      },
                    ),
            ),

            SizedBox(height: 20),

            Container(
              height: 250,
              color: Colors.grey[200],
              child: imagenPick == null
                  ? Center(child: Text("No hay foto"))
                  : kIsWeb
                      ? (imagenBytes != null
                          ? Image.memory(imagenBytes!, fit: BoxFit.cover)
                          : Center(child: Text("Cargando imagen...")))
                      : Image.file(File(imagenPick!.path), fit: BoxFit.cover),
            ),

            SizedBox(height: 10),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton.icon(
                    onPressed: pickImage,
                    icon: Icon(Icons.camera_alt),
                    label: Text("Tomar Foto")),
                ElevatedButton.icon(
                    onPressed: getLocation,
                    icon: Icon(Icons.gps_fixed),
                    label: Text("Obtener GPS")),
              ],
            ),

            SizedBox(height: 10),

            Text(gpsStatus,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: pos == null ? Colors.red : Colors.green[700])),

            SizedBox(height: 20),

            ElevatedButton(
                onPressed: sending ? null : submit,
                style:
                    ElevatedButton.styleFrom(padding: EdgeInsets.symmetric(vertical: 15)),
                child: sending
                    ? CircularProgressIndicator(color: Colors.white)
                    : Text("PAQUETE ENTREGADO", style: TextStyle(fontSize: 16)))
          ],
        ),
      ),
    );
  }
}