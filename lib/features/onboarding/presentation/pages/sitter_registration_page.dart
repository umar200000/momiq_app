import '../../../customer/data/customer_api.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/config/auth_features.dart';
import '../../../listings/data/listing_store.dart';
import '../../../listings/presentation/listing_style.dart';
import '../../../home/presentation/pages/sitter_home_page.dart';
import '../../../../core/localization/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/profile_photo_source.dart';
import '../widgets/home_photos_grid.dart';
import '../widgets/onboarding_shell.dart';
import '../../../auth/presentation/back_to_phone.dart';

class SitterRegistrationPage extends StatefulWidget {
  const SitterRegistrationPage({super.key, this.photoSource});
  final ProfilePhotoSource? photoSource;
  @override
  State<SitterRegistrationPage> createState() => _SitterRegistrationPageState();
}

class _SitterRegistrationPageState extends State<SitterRegistrationPage> {
  late final ProfilePhotoSource _photos =
      widget.photoSource ?? ProfilePhotoSource();
  final _experience = TextEditingController();
  final _identityForm = GlobalKey<FormState>();
  final _first = TextEditingController(text: '');
  final _last = TextEditingController(text: '');
  final List<Uint8List> _home = [];
  Uint8List? _avatar;
  int? _years;
  // Required: the sitter must choose explicitly, nothing is preselected.
  HousingType? _housing;
  bool _submitting = false;
  bool _submitted = false;
  bool _picking = false;
  bool _choosingPhoto = false;
  final _sectionKeys = List.generate(4, (_) => GlobalKey());
  final _housingKey = GlobalKey();
  bool get _homeValid =>
      _home.length >= minHomePhotos && _home.length <= maxHomePhotos;
  List<bool> get _valid => [
    true, // Profile photo is optional.
    true, // Experience years are optional.
    true, // Experience details are optional.
    _homeValid,
  ];
  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _experience.dispose();
    super.dispose();
  }

  Future<void> _pick(bool profile) async {
    if (_picking || _choosingPhoto || (!profile && _home.length >= 9)) return;
    setState(() => _choosingPhoto = true);
    FocusScope.of(context).unfocus();
    try {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        backgroundColor: formSurface,
        showDragHandle: true,
        builder: (sheetContext) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                key: const ValueKey('photoGallery'),
                leading: const Icon(
                  Icons.photo_library_outlined,
                  color: AppColors.brown,
                ),
                title: Text(
                  context.tr('Galereya'),
                  style: profileText(17, bold: true),
                ),
                onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
              ),
              ListTile(
                key: const ValueKey('photoCamera'),
                leading: const Icon(
                  Icons.camera_alt_outlined,
                  color: AppColors.brown,
                ),
                title: Text(
                  context.tr('Kamera'),
                  style: profileText(17, bold: true),
                ),
                onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      );
      if (!mounted || source == null) return;
      setState(() {
        _choosingPhoto = false;
        _picking = true;
      });
      if (profile) {
        final image = await _photos.pickProfile(source: source);
        if (mounted && image != null) {
          if (image.length > 3 * 1024 * 1024) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  lt(
                    'Rasm 3 MB dan kichik bo‘lishi kerak.',
                    'Photo must be under 3 MB.',
                    'Фото должно быть меньше 3 МБ.',
                  ),
                ),
              ),
            );
          } else {
            setState(() => _avatar = image);
          }
        }
      } else {
        final images = await _photos.pickHome(9 - _home.length, source: source);
        if (mounted) {
          setState(() => _home.addAll(images.take(9 - _home.length)));
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                'Rasmni ochib bo‘lmadi. Kamera yoki galereya ruxsatini tekshirib, qayta urinib ko‘ring.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _picking = false;
          _choosingPhoto = false;
        });
      }
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitted = true);
    final namesValid = _identityForm.currentState?.validate() ?? false;
    final invalid = !namesValid
        ? _identityForm.currentContext
        : _housing == null
        ? _housingKey.currentContext
        : !_homeValid
        ? _sectionKeys[3].currentContext
        : null;
    if (!namesValid || _housing == null || !_homeValid) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              !namesValid
                  ? lt(
                      'Ism va familiyani kiriting.',
                      'Enter your first and last name.',
                      'Введите имя и фамилию.',
                    )
                  : _housing == null
                  ? lt(
                      'Uy turini tanlang.',
                      'Choose your home type.',
                      'Выберите тип жилья.',
                    )
                  : lt(
                      'Kamida 3 ta uy rasmini yuklang.',
                      'Add at least 3 home photos.',
                      'Добавьте минимум 3 фото дома.',
                    ),
            ),
          ),
        );
      if (invalid != null) {
        await Scrollable.ensureVisible(
          invalid,
          duration: const Duration(milliseconds: 250),
        );
      }
      return;
    }
    final housing = _housing!;
    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    try {
      final api = await CustomerApi.restore();
      if (CustomerApi.enabled && api == null) {
        throw StateError('Hisobingizga qayta kiring');
      }
      if (api != null) {
        final data = await api.request('GET', '/me');
        final account = Map<String, dynamic>.from(data['account']);
        account['profile'] = {
          'first': _first.text.trim(),
          'last': _last.text.trim(),
          'photo': _avatar == null ? null : base64Encode(_avatar!),
        };
        account['sitterProfile'] = {
          'years': _years,
          'about': _experience.text.trim(),
          'homePhotos': _home.map(base64Encode).toList(),
          'housing': housing.name,
        };
        final saved = await api.request('PUT', '/me', account);
        await CustomerApi.rememberAccount(
          Map<String, dynamic>.from(saved['account']),
        );
      }
      await ListingStore.instance.setHousing(housing);
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString('mock.profile.first', _first.text.trim()) ||
          !await prefs.setString('mock.profile.last', _last.text.trim())) {
        throw StateError('Profile save failed');
      }
      if (_avatar != null &&
          !await prefs.setString(
            'mock.profile.avatar',
            base64Encode(_avatar!),
          )) {
        throw StateError('Photo save failed');
      }
      if (!mounted) return;
      // Experience and the profile photo stay optional.
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => SitterHomePage(
            avatar: _avatar,
            firstName: _first.text.trim(),
            lastName: _last.text.trim(),
          ),
        ),
        (_) => false,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(problemText(ListingProblem.storage))),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  InputDecoration _decoration({
    String? hint,
    bool error = false,
    Widget? suffix,
  }) => InputDecoration(
    hintText: hint,
    suffixIcon: suffix,
    filled: true,
    fillColor: formSurface,
    hintStyle: profileText(
      14,
    ).copyWith(color: AppColors.brown.withValues(alpha: .65)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: error ? Colors.red.shade700 : formBorder),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: error ? Colors.red.shade700 : formBorder),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(
        color: error ? Colors.red.shade700 : AppColors.gold,
        width: 1.7,
      ),
    ),
  );

  Widget _label(String text, {String? helper}) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr(text), style: profileText(18, bold: true)),
        if (helper != null) ...[
          const SizedBox(height: 5),
          Text(context.tr(helper), style: profileText(13)),
        ],
      ],
    ),
  );

  Widget _section(int index, Widget child) => Container(
    key: _sectionKeys[index],
    margin: const EdgeInsets.only(bottom: 24),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      border: _submitted && !_valid[index]
          ? Border.all(color: Colors.red.shade700)
          : null,
    ),
    padding: const EdgeInsets.all(2),
    child: child,
  );

  @override
  Widget build(BuildContext context) =>
      BackToPhoneScope(customer: false, child: _page(context));

  Widget _page(BuildContext context) => OnboardingShell(
    onBack: () => backToPhone(context, customer: false),
    child: SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('Ro‘yxatdan o‘tish'),
                style: profileText(28, bold: true),
              ),
              const SizedBox(height: 24),
              _section(
                0,
                Center(
                  child: Column(
                    children: [
                      Semantics(
                        label: context.tr(
                          'Profil rasmini yuklash yoki almashtirish',
                        ),
                        button: true,
                        child: InkWell(
                          key: const ValueKey('profileUpload'),
                          onTap: _picking || _submitting
                              ? null
                              : () => _pick(true),
                          borderRadius: BorderRadius.circular(60),
                          child: Stack(
                            children: [
                              Container(
                                width: 96,
                                height: 96,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFFDBD0C5),
                                  border: Border.all(color: formBorder),
                                ),
                                child: _avatar == null
                                    ? const Icon(
                                        Icons.person_outline_rounded,
                                        size: 48,
                                        color: AppColors.brown,
                                      )
                                    : ClipOval(
                                        child: Image.memory(
                                          _avatar!,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                              ),
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: AppColors.gold,
                                  ),
                                  child: const Icon(
                                    Icons.camera_alt_outlined,
                                    size: 20,
                                    color: AppColors.chocolate,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        lt(
                          'Profil rasmi (ixtiyoriy)',
                          'Profile photo (optional)',
                          'Фото профиля (необязательно)',
                        ),
                        style: profileText(16, bold: true),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        lt(
                          'Rasmsiz ham ro‘yxatdan o‘tishingiz mumkin.',
                          'You can register without a photo.',
                          'Можно зарегистрироваться без фото.',
                        ),
                        style: profileText(12),
                      ),
                      if (_avatar != null)
                        TextButton(
                          key: const ValueKey('removeSitterProfilePhoto'),
                          onPressed: _picking || _submitting
                              ? null
                              : () => setState(() => _avatar = null),
                          child: Text(
                            lt(
                              'Rasmni olib tashlash',
                              'Remove photo',
                              'Удалить фото',
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Form(
                key: _identityForm,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _identity('Ism', _first, 'sitterFirst')),
                    const SizedBox(width: 12),
                    Expanded(child: _identity('Familiya', _last, 'sitterLast')),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              Text(
                lt('Uy turi', 'Home type', 'Тип жилья'),
                key: _housingKey,
                style: profileText(18, bold: true),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final type in [
                    HousingType.house,
                    HousingType.apartment,
                  ]) ...[
                    if (type == HousingType.apartment)
                      const SizedBox(width: 10),
                    Expanded(
                      child: Semantics(
                        selected: _housing == type,
                        button: true,
                        child: Material(
                          color: _housing == type
                              ? const Color(0xFFFFECCE)
                              : formSurface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                            side: BorderSide(
                              color: _housing == type
                                  ? AppColors.gold
                                  : _submitted && _housing == null
                                  ? Colors.red.shade700
                                  : listingBorder,
                              width: _housing == type ? 1.4 : 1,
                            ),
                          ),
                          child: InkWell(
                            key: ValueKey('housing-${type.name}'),
                            borderRadius: BorderRadius.circular(9),
                            onTap: () => setState(() => _housing = type),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 13,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    type == HousingType.house
                                        ? Icons.home_outlined
                                        : Icons.apartment_outlined,
                                    color: AppColors.brown,
                                    size: 27,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      type == HousingType.house
                                          ? lt('Hovli', 'House', 'Дом')
                                          : lt(
                                              'Kvartira',
                                              'Apartment',
                                              'Квартира',
                                            ),
                                      style: profileText(12, bold: true),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    _housing == type
                                        ? Icons.radio_button_checked
                                        : Icons.radio_button_off,
                                    size: 20,
                                    color: _housing == type
                                        ? AppColors.gold
                                        : formBorder,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 26),
              _section(
                1,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label(
                      lt(
                        'Tajribangiz (ixtiyoriy)',
                        'Your experience (optional)',
                        'Ваш опыт (необязательно)',
                      ),
                    ),
                    TextField(
                      key: const ValueKey('experienceYears'),
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(2),
                      ],
                      style: profileText(15),
                      decoration: _decoration(
                        hint: context.tr('Necha yildan beri?'),
                      ).copyWith(suffixText: context.tr('yil')),
                      onTapOutside: (_) =>
                          FocusManager.instance.primaryFocus?.unfocus(),
                      onChanged: (value) =>
                          setState(() => _years = int.tryParse(value)),
                    ),
                  ],
                ),
              ),
              _section(
                2,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label(
                      lt(
                        'Tajribangiz haqida (ixtiyoriy)',
                        'About your experience (optional)',
                        'О вашем опыте (необязательно)',
                      ),
                    ),
                    TextField(
                      key: const ValueKey('experienceDetails'),
                      controller: _experience,
                      minLines: 4,
                      maxLines: 7,
                      maxLength: 1500,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: _decoration(
                        hint: context.tr(
                          'Hayvonlarga qanday g‘amxo‘rlik qilasiz?',
                        ),
                      ),
                      onTapOutside: (_) =>
                          FocusManager.instance.primaryFocus?.unfocus(),
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                ),
              ),
              _section(
                3,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label(
                      context.tr('Uy rasmlari'),
                      helper: 'Kamida 3 ta, ko‘pi bilan 9 ta.',
                    ),
                    HomePhotosGrid(
                      photos: _home,
                      picking: _picking,
                      enabled: !_submitting,
                      onAdd: () => _pick(false),
                      onRemove: (index) =>
                          setState(() => _home.removeAt(index)),
                    ),
                  ],
                ),
              ),
              const Divider(color: formBorder),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 19,
                    color: AppColors.brown,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      lt(
                        'Ism, familiya, uy turi va kamida 3 ta uy rasmi majburiy. Tajriba ixtiyoriy.',
                        'Name, home type and at least 3 home photos are required. Experience is optional.',
                        'Имя, фамилия, тип жилья и минимум 3 фото дома обязательны. Опыт необязателен.',
                      ),
                      style: profileText(13),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              ProfileButton(
                key: const ValueKey('registerSubmit'),
                loading: _submitting,
                label: context.tr('Ro‘yxatdan o‘tish'),
                onPressed: _picking || _submitting ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _identity(String label, TextEditingController controller, String id) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr(label), style: profileText(14, bold: true)),
          const SizedBox(height: 8),
          TextFormField(
            key: ValueKey(id),
            controller: controller,
            readOnly: myIdEnabled,
            textCapitalization: TextCapitalization.words,
            autofillHints: [
              id == 'sitterFirst'
                  ? AutofillHints.givenName
                  : AutofillHints.familyName,
            ],
            validator: (value) => value == null || value.trim().isEmpty
                ? lt('Kiriting', 'Required', 'Заполните')
                : null,
            style: profileText(14, bold: true),
            decoration: _decoration(
              hint: context.tr(label),
              suffix: myIdEnabled
                  ? const Icon(
                      Icons.lock_outline_rounded,
                      size: 17,
                      color: AppColors.brown,
                    )
                  : null,
            ),
          ),
        ],
      );
}
