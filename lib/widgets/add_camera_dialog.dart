import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../models/camera_model.dart';
import '../theme/colors.dart';

class AddCameraDialog extends StatefulWidget {
  const AddCameraDialog({super.key, this.camera});

  final CameraModel? camera;

  @override
  State<AddCameraDialog> createState() => _AddCameraDialogState();
}

class _AddCameraDialogState extends State<AddCameraDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _ipController = TextEditingController();
  final _portController = TextEditingController(
    text: '${CameraModel.defaultPort}',
  );
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  String _streamPath = CameraModel.defaultStreamPath;
  bool _obscurePassword = true;

  bool get _isEditMode => widget.camera != null;

  @override
  void initState() {
    super.initState();
    final camera = widget.camera;
    if (camera != null) {
      _nameController.text = camera.name;
      _ipController.text = camera.ipAddress;
      _portController.text = '${camera.port}';
      _streamPath = camera.normalizedStreamPath;
      _usernameController.text = camera.username;
      _passwordController.text = camera.password;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ipController.dispose();
    _portController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final parsedPort =
        int.tryParse(_portController.text.trim()) ?? CameraModel.defaultPort;
    final camera = CameraModel(
      id: widget.camera?.id ?? const Uuid().v4(),
      name: _nameController.text.trim(),
      ipAddress: CameraModel.sanitizeHostInput(_ipController.text),
      port: parsedPort,
      streamPath: _streamPath,
      username: _usernameController.text.trim(),
      password: _passwordController.text,
    );
    Navigator.pop(context, camera);
  }

  @override
  Widget build(BuildContext context) {
    final streamOptions = {'stream1', 'stream2', _streamPath}.toList();

    return Dialog(
      backgroundColor: AppColors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SizedBox(
        width: 410,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: const Color(0xFF102A35),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.videocam_outlined,
                        color: AppColors.accent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isEditMode ? 'Edit camera' : 'Add a camera',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Connect using your camera’s RTSP details.',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, size: 18),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _field(
                  controller: _nameController,
                  label: 'Camera name',
                  icon: Icons.label_outline,
                  validator: (value) => _required(value, 'Enter a camera name'),
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: _field(
                        controller: _ipController,
                        label: 'IP address or host',
                        icon: Icons.lan_outlined,
                        validator: _validateHost,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: _field(
                        controller: _portController,
                        label: 'Port',
                        icon: Icons.numbers,
                        validator: _validatePort,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _streamPath,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textPrimary,
                  ),
                  dropdownColor: AppColors.card,
                  decoration: InputDecoration(
                    labelText: 'Stream quality',
                    prefixIcon: const Icon(Icons.hd_outlined, size: 17),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  items: streamOptions
                      .map(
                        (path) => DropdownMenuItem(
                          value: path,
                          child: Text(
                            path == 'stream1'
                                ? 'High quality (stream1)'
                                : path == 'stream2'
                                ? 'Low bandwidth (stream2)'
                                : path,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _streamPath = value);
                  },
                ),
                const SizedBox(height: 10),
                _field(
                  controller: _usernameController,
                  label: 'Username',
                  icon: Icons.person_outline,
                  validator: (value) => _required(value, 'Enter a username'),
                ),
                const SizedBox(height: 10),
                _field(
                  controller: _passwordController,
                  label: 'Password',
                  icon: Icons.lock_outline,
                  obscureText: _obscurePassword,
                  validator: (value) => _required(value, 'Enter a password'),
                  suffix: IconButton(
                    tooltip: _obscurePassword
                        ? 'Show password'
                        : 'Hide password',
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 18,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Icon(
                      Icons.lock_outline,
                      color: AppColors.textSecondary,
                      size: 13,
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'Login details are protected on this device.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 10,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 6),
                    FilledButton(
                      onPressed: _save,
                      child: Text(_isEditMode ? 'Save' : 'Add camera'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String? _required(String? value, String message) =>
      value == null || value.trim().isEmpty ? message : null;

  String? _validateHost(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Enter an IP address';
    }
    final sanitized = CameraModel.sanitizeHostInput(value);
    if (sanitized.isEmpty) {
      return 'Enter a valid host';
    }
    if (RegExp(r'\s').hasMatch(sanitized)) {
      return 'Host cannot contain spaces';
    }
    return null;
  }

  String? _validatePort(String? value) {
    final trimmed = value?.trim() ?? '';
    final parsed = int.tryParse(trimmed);
    if (parsed == null || parsed < 1 || parsed > 65535) {
      return '1–65535';
    }
    return null;
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? Function(String?)? validator,
    bool obscureText = false,
    Widget? suffix,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      obscureText: obscureText,
      onFieldSubmitted: (_) => _save(),
      style: const TextStyle(fontSize: 12),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 17),
        suffixIcon: suffix,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
      ),
    );
  }
}
