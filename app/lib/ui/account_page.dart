import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../account/account.dart';
import '../gen/config.dart';
import '../session.dart';
import 'logo.dart';
import 'theme.dart';

/// The driver's round avatar: the photo (local copy, else the server's), or
/// the initials on the brand's pale disc.
class DriverAvatar extends StatelessWidget {
  const DriverAvatar({super.key, required this.session, this.radius = 22, this.preview});
  final Session session;
  final double radius;
  final Uint8List? preview; // a photo picked but not saved yet

  @override
  Widget build(BuildContext context) {
    final a = session.account;
    ImageProvider? image;
    if (preview != null) {
      image = MemoryImage(preview!);
    } else if (session.photoFile != null) {
      image = FileImage(session.photoFile!);
    } else if (a != null && a.hasPhoto) {
      image = NetworkImage('${AccountService.photoUrl(session.apiUrl, a.id)}?v=${session.photoVersion}');
    }
    final initials = a?.initials ?? DriverAccount(id: '', phone: '', name: gateway.account.defaultName).initials;
    return CircleAvatar(
      key: ValueKey('${session.photoVersion}-${preview?.length}'),
      radius: radius,
      backgroundColor: Palette.paleFill,
      foregroundImage: image,
      child: Text(
        initials,
        style: TextStyle(fontSize: radius * 0.75, fontWeight: FontWeight.w600, color: Palette.blue),
      ),
    );
  }
}

/// Sign-in on first start and the account afterwards: phone number (the
/// driver's key on the server), full name, photo.
class AccountPage extends StatefulWidget {
  const AccountPage({super.key, required this.session, this.firstStart = false});
  final Session session;
  final bool firstStart;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  late final TextEditingController _phone;
  late final TextEditingController _name;
  Uint8List? _photo;
  bool _saving = false;

  Session get s => widget.session;

  @override
  void initState() {
    super.initState();
    _phone = TextEditingController(text: s.account?.phone ?? gateway.account.defaultPhone);
    _name = TextEditingController(text: s.account?.name ?? gateway.account.defaultName);
  }

  @override
  void dispose() {
    _phone.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    final x = await ImagePicker().pickImage(
      source: source,
      maxWidth: gateway.account.photoMaxPx.toDouble(),
      maxHeight: gateway.account.photoMaxPx.toDouble(),
      imageQuality: gateway.account.photoQuality,
      preferredCameraDevice: CameraDevice.front,
    );
    if (x == null) return;
    final bytes = await x.readAsBytes();
    if (mounted) setState(() => _photo = bytes);
  }

  Future<void> _choosePhoto() => showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take a photo'),
            onTap: () {
              Navigator.pop(ctx);
              _pick(ImageSource.camera);
            },
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from gallery'),
            onTap: () {
              Navigator.pop(ctx);
              _pick(ImageSource.gallery);
            },
          ),
        ],
      ),
    ),
  );

  Future<void> _save() async {
    if (_phone.text.trim().isEmpty || _name.text.trim().isEmpty) return;
    setState(() => _saving = true);
    final err = await s.saveAccount(phone: _phone.text, name: _name.text, photo: _photo);
    if (!mounted) return;
    setState(() => _saving = false);
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    } else if (!widget.firstStart) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.firstStart;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !first,
        toolbarHeight: first ? 96 : null,
        title: first ? const FleetPulseLogo(size: 60) : const Text('Account'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          children: [
            if (first) ...[
              Text('Sign in', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 6),
              Text(
                'Your phone number links your trips and driving data to you. '
                'Add your full name and a photo so the dispatcher knows who is driving.',
                style: TextStyle(color: Palette.text2, fontSize: 15),
              ),
              const SizedBox(height: 20),
            ],
            Center(
              child: Stack(
                children: [
                  DriverAvatar(session: s, radius: 56, preview: _photo),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: IconButton.filled(
                      tooltip: 'Add photo',
                      icon: const Icon(Icons.photo_camera_outlined),
                      onPressed: _choosePhoto,
                    ),
                  ),
                ],
              ),
            ),
            Center(
              child: TextButton(
                onPressed: _choosePhoto,
                child: Text(s.account?.hasPhoto == true || _photo != null ? 'Change photo' : 'Upload a photo'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone number', prefixIcon: Icon(Icons.phone_outlined)),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Full name', prefixIcon: Icon(Icons.person_outline)),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: _saving
                    ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 3))
                    : Text(first ? 'Sign in' : 'Save', style: const TextStyle(fontSize: 17)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
