import 'inventory_store.dart';

Future<InventoryStore> openInventoryStore() async => MemoryInventoryStore();
TokenVault createTokenVault() => MemoryTokenVault();
