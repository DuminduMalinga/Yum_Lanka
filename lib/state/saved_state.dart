import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../data/account_repository.dart';
import '../data/auth_repository.dart';
import '../data/mock_data.dart';
import '../data/models.dart';
import 'app_state.dart';
import 'auth_state.dart';

/// Null without an API: saved data then stays on this device.
final accountRepositoryProvider = Provider<AccountRepository?>((ref) {
  if (apiUrl.isEmpty) return null;
  final repository = ApiAccountRepository(apiUrl);
  ref.onDispose(repository.close);
  return repository;
});

/// A message about a change that couldn't be saved, shown by the app as a snack bar.
class SyncProblem extends Notifier<({String message, int serial})?> {
  int _serial = 0;

  @override
  ({String message, int serial})? build() => null;

  void report(String message) => state = (message: message, serial: ++_serial);
}

final syncProblemProvider = NotifierProvider<SyncProblem, ({String message, int serial})?>(SyncProblem.new);

/// Demo mode starts with two made-up addresses; a new account starts with none.
const demoAddresses = [
  Address(id: 'home', label: 'Home', line: MockData.homeAddress, city: 'Colombo', isDefault: true),
  Address(id: 'work', label: 'Work', line: '42 Dharmapala Mawatha, Colombo 07', city: 'Colombo'),
];

/// With an account the server holds the addresses and this keeps a copy for offline use.
/// Changes throw [AuthException] if they can't be saved.
class AddressesNotifier extends Notifier<List<Address>> {
  late String _key;
  int _revision = 0;

  @override
  List<Address> build() {
    final userId = ref.watch(authProvider.select((user) => user?.id));
    _key = userId == null ? 'addresses' : 'addresses:$userId';
    if (userId != null && ref.watch(accountRepositoryProvider) != null) scheduleMicrotask(sync);
    final raw = ref.read(prefsProvider).getString(_key);
    if (raw != null) {
      try {
        return [for (final a in jsonDecode(raw) as List) Address.fromJson(a as Map<String, dynamic>)];
      } catch (_) {
        // Unreadable: fall through to the starting list.
      }
    }
    return userId == null ? demoAddresses : const [];
  }

  /// The account to talk to, or null in demo mode.
  (AccountRepository, String)? get _remote {
    final repository = ref.read(accountRepositoryProvider);
    final token = ref.read(authProvider) == null ? null : ref.read(authProvider.notifier).token;
    return repository == null || token == null ? null : (repository, token);
  }

  void _set(List<Address> next) {
    state = next;
    ref.read(prefsProvider).setString(_key, jsonEncode([for (final a in next) a.toJson()]));
  }

  Future<void> sync() async {
    if (!ref.mounted) return;
    final remote = _remote;
    if (remote == null) return;
    final (repository, token) = remote;
    final key = _key, revision = _revision;
    try {
      final list = await repository.addresses(token);
      // Ignore an answer that is older than a change, or belongs to another account.
      if (ref.mounted && key == _key && revision == _revision) _set(list);
    } on AuthException catch (e) {
      if (e.unauthorized && ref.mounted) await ref.read(authProvider.notifier).verify();
    }
  }

  Future<void> _change(
    Future<List<Address>> Function(AccountRepository, String) onServer,
    List<Address> Function() onDevice,
  ) async {
    final remote = _remote;
    final key = _key;
    _revision++;
    if (remote == null) {
      // A signed-in user without a session must not write to the demo list.
      _set(onDevice());
      return;
    }
    try {
      final list = await onServer(remote.$1, remote.$2);
      if (ref.mounted && key == _key) _set(list);
    } on AuthException catch (e) {
      if (e.unauthorized && ref.mounted) await ref.read(authProvider.notifier).verify();
      rethrow;
    }
  }

  List<Address> _withDefault(List<Address> list, String id) => [for (final a in list) a.copyWith(isDefault: a.id == id)];

  /// Adds (empty id) or updates. A new address becomes the selected one.
  Future<void> save(Address address) => _change((r, t) => r.saveAddress(t, address), () {
    if (address.id.isNotEmpty) {
      return [for (final a in state) a.id == address.id ? address.copyWith(isDefault: a.isDefault) : a];
    }
    final id = const Uuid().v4();
    return _withDefault([...state, address.copyWith(id: id)], id);
  });

  Future<void> choose(String id) => _change((r, t) => r.chooseAddress(t, id), () => _withDefault(state, id));

  Future<void> remove(String id) => _change((r, t) => r.removeAddress(t, id), () {
    final rest = [for (final a in state) if (a.id != id) a];
    return rest.isEmpty || rest.any((a) => a.isDefault) ? rest : _withDefault(rest, rest.first.id);
  });
}

final addressesProvider = NotifierProvider<AddressesNotifier, List<Address>>(AddressesNotifier.new);

/// Where orders go, or null until the user adds an address.
final selectedAddressProvider = Provider<Address?>((ref) {
  final addresses = ref.watch(addressesProvider);
  return addresses.where((a) => a.isDefault).firstOrNull ?? addresses.firstOrNull;
});
