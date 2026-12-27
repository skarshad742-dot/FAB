import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

// NOTE: Run flutterfire configure once to auto-generate firebase_options.dart
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const FAliBrosApp());
}

class FAliBrosApp extends StatelessWidget {
  const FAliBrosApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'F. Ali Bros',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF1B365D),
        useMaterial3: true,
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final user = snapshot.data;
        if (user == null) return const PhoneLoginScreen();

        return FutureBuilder<DocumentSnapshot>(
          future: FirebaseFirestore.instance.collection('admins').doc(user.uid).get(),
          builder: (context, adminSnap) {
            if (adminSnap.connectionState == ConnectionState.waiting) {
              return const Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            if (adminSnap.hasData &&
                adminSnap.data!.exists &&
                (adminSnap.data!.data() as Map<String, dynamic>)['role'] == 'admin') {
              return const AdminDashboardScreen();
            }
            return const CustomerHomeScreen();
          },
        );
      },
    );
  }
}

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  String? _verificationId;
  bool _loading = false;
  String? _error;

  Future<void> _sendOtp() async {
    final raw = _phoneCtrl.text.trim();
    if (raw.length != 10) {
      setState(() => _error = 'Enter a valid 10-digit mobile number');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });

    await FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: '+91$raw',
      timeout: const Duration(seconds: 60),
      verificationCompleted: (cred) async {
        await FirebaseAuth.instance.signInWithCredential(cred);
      },
      verificationFailed: (e) {
        if (!mounted) return;
        setState(() {
          _error = e.message ?? 'OTP failed';
          _loading = false;
        });
      },
      codeSent: (verId, _) {
        if (!mounted) return;
        setState(() {
          _verificationId = verId;
          _loading = false;
        });
      },
      codeAutoRetrievalTimeout: (_) {},
    );
  }

  Future<void> _verifyOtp() async {
    if (_verificationId == null || _otpCtrl.text.trim().length != 6) {
      setState(() => _error = 'Enter the 6-digit OTP');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cred = PhoneAuthProvider.credential(
        verificationId: _verificationId!,
        smsCode: _otpCtrl.text.trim(),
      );
      await FirebaseAuth.instance.signInWithCredential(cred);
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await FirebaseFirestore.instance.collection('customers').doc(user.uid).set({
          'phone': user.phoneNumber ?? '',
          'lastLogin': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Invalid OTP. Please try again.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'F. Ali Bros',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              const Text(
                'Indo-Western • Kids Wear • Kurtas • Khan Dress',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 36),
              if (_verificationId == null) ...[
                TextField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  decoration: const InputDecoration(
                    labelText: 'Mobile Number',
                    prefixText: '+91 ',
                    border: OutlineInputBorder(),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _loading ? null : _sendOtp,
                  style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                  child: _loading ? const CircularProgressIndicator() : const Text('Send OTP'),
                ),
              ] else ...[
                TextField(
                  controller: _otpCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: 'Enter 6-digit OTP',
                    border: OutlineInputBorder(),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _loading ? null : _verifyOtp,
                  style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                  child: _loading ? const CircularProgressIndicator() : const Text('Verify & Continue'),
                ),
                TextButton(
                  onPressed: () => setState(() => _verificationId = null),
                  child: const Text('Change mobile number'),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red)),
              ],
              const SizedBox(height: 40),
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AdminLoginScreen()),
                ),
                child: const Text('Admin Login', style: TextStyle(color: Colors.grey, fontSize: 12)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  Future<void> _login() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
      );
      final doc = await FirebaseFirestore.instance.collection('admins').doc(cred.user!.uid).get();
      if (!doc.exists || (doc.data()?['role'] != 'admin')) {
        await FirebaseAuth.instance.signOut();
        throw Exception('Access denied: Admin account only.');
      }
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Admin Login')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Owner / Admin Access Only',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Admin Email', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _passCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _loading ? null : _login,
              style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              child: _loading ? const CircularProgressIndicator() : const Text('Sign In'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Colors.red), textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }
}

class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({super.key});

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  final List> _cart = [];

  double get _cartTotal =>
      _cart.fold(0, (sum, item) => sum + ((item['price'] as double) * (item['qty'] as int)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('F. Ali Bros'),
        actions: [
          IconButton(
            tooltip: 'Support & Policies',
            icon: const Icon(Icons.support_agent),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SupportPolicyScreen()),
            ),
          ),
          IconButton(
            tooltip: 'My Orders',
            icon: const Icon(Icons.receipt_long),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CustomerOrdersScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout),
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      floatingActionButton: _cart.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () async {
                final ordered = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CheckoutScreen(totalAmount: _cartTotal, items: _cart),
                  ),
                );
                if (ordered == true && mounted) {
                  setState(() => _cart.clear());
                }
              },
              icon: const Icon(Icons.shopping_cart),
              label: Text('Cart (${_cart.length}) • ₹${_cartTotal.toStringAsFixed(0)}'),
            ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('products')
            .where('isActive', isEqualTo: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('No products listed yet. Check back soon!'));
          }

          return GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 0.70,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: docs.length,
            itemBuilder: (context, i) {
              final doc = docs[i];
              final d = doc.data() as Map<String, dynamic>;
              final sizes = Map<String, dynamic>.from(d['sizeStock'] ?? {});
              final firstAvailableSize = sizes.entries
                  .firstWhere((e) => (e.value as num) > 0, orElse: () => const MapEntry('M', 0))
                  .key;

              return Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: (d['imageUrl'] ?? '').toString().isNotEmpty
                          ? Image.network(d['imageUrl'], fit: BoxFit.cover)
                          : const Icon(Icons.checkroom, size: 60, color: Colors.grey),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(d['name'] ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text('₹${d['price'] ?? 0}',
                              style: const TextStyle(color: Colors.green, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: () {
                                setState(() {
                                  _cart.add({
                                    'productId': doc.id,
                                    'productName': d['name'] ?? '',
                                    'size': firstAvailableSize,
                                    'qty': 1,
                                    'price': (d['price'] ?? 0).toDouble(),
                                  });
                                });
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Added ${d['name']} to cart')),
                                );
                              },
                              child: const Text('Add'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class CustomerOrdersScreen extends StatelessWidget {
  const CustomerOrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    return Scaffold(
      appBar: AppBar(title: const Text('My Orders')),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('orders')
            .where('customerUid', isEqualTo: uid)
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) return const Center(child: Text('You have no orders yet.'));

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            itemBuilder: (context, i) {
              final d = docs[i].data() as Map<String, dynamic>;
              return Card(
                child: ListTile(
                  title: Text('Total: ₹${d['totalAmount'] ?? 0} (${d['paymentStatus'] ?? ''})'),
                  subtitle: Text('Status: ${d['status'] ?? 'Placed'} • ${d['address'] ?? ''}'),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class CheckoutScreen extends StatefulWidget {
  final double totalAmount;
  final List> items;

  const CheckoutScreen({super.key, required this.totalAmount, required this.items});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _pincodeCtrl = TextEditingController();
  String _paymentMode = 'ONLINE';
  late Razorpay _razorpay;
  bool _processing = false;

  @override
  void initState() {
    super.initState();
    _phoneCtrl.text = FirebaseAuth.instance.currentUser?.phoneNumber ?? '';
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse r) {
      _saveOrder(paymentStatus: 'PAID', paymentId: r.paymentId ?? '');
    });
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse r) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Payment failed: ${r.message}')),
      );
    });
  }

  @override
  void dispose() {
    _razorpay.clear();
    super.dispose();
  }

  void _placeOrder() {
    if (_nameCtrl.text.trim().isEmpty ||
        _phoneCtrl.text.trim().isEmpty ||
        _addressCtrl.text.trim().isEmpty ||
        _pincodeCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill all delivery details.')),
      );
      return;
    }

    if (_paymentMode == 'COD') {
      _saveOrder(paymentStatus: 'COD_PENDING', paymentId: '');
    } else {
      _razorpay.open({
        'key': 'rzp_test_REPLACE_WITH_YOUR_KEY',
        'amount': (widget.totalAmount * 100).toInt(),
        'name': 'F. Ali Bros',
        'description': 'Order Payment',
        'prefill': {'contact': _phoneCtrl.text.trim()},
      });
    }
  }

  Future<void> _saveOrder({required String paymentStatus, required String paymentId}) async {
    setState(() => _processing = true);
    final uid = FirebaseAuth.instance.currentUser!.uid;

    await FirebaseFirestore.instance.collection('orders').add({
      'customerUid': uid,
      'customerName': _nameCtrl.text.trim(),
      'phone': _phoneCtrl.text.trim(),
      'address': _addressCtrl.text.trim(),
      'pincode': _pincodeCtrl.text.trim(),
      'items': widget.items,
      'totalAmount': widget.totalAmount,
      'paymentMethod': _paymentMode,
      'paymentStatus': paymentStatus,
      'paymentId': paymentId,
      'status': 'Placed',
      'createdAt': FieldValue.serverTimestamp(),
    });

    if (!mounted) return;
    setState(() => _processing = false);
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Delivery & Payment')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'Full Name', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Mobile Number', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _addressCtrl,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Full Delivery Address', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pincodeCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'PIN Code', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 16),
          RadioListTile<String>(
            title: const Text('Pay Online (UPI / Card / Netbanking)'),
            value: 'ONLINE',
            groupValue: _paymentMode,
            onChanged: (v) => setState(() => _paymentMode = v!),
          ),
          RadioListTile<String>(
            title: const Text('Cash on Delivery (COD)'),
            value: 'COD',
            groupValue: _paymentMode,
            onChanged: (v) => setState(() => _paymentMode = v!),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _processing ? null : _placeOrder,
            style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            child: _processing
                ? const CircularProgressIndicator()
                : Text('Place Order — ₹${widget.totalAmount.toStringAsFixed(0)}'),
          ),
        ],
      ),
    );
  }
}

class SupportPolicyScreen extends StatelessWidget {
  const SupportPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Support & Policies')),
      body: FutureBuilder<DocumentSnapshot>(
        future: FirebaseFirestore.instance.collection('settings').doc('store').get(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final d = (snapshot.data!.data() as Map<String, dynamic>?) ?? {};
          final phone = (d['supportPhone'] ?? '').toString();
          final whatsapp = (d['supportWhatsApp'] ?? '').toString();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (phone.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.call),
                  title: Text('Call Support: $phone'),
                  onTap: () => launchUrl(Uri.parse('tel:$phone')),
                ),
              if (whatsapp.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.chat),
                  title: Text('WhatsApp: $whatsapp'),
                  onTap: () => launchUrl(Uri.parse('https://wa.me/$whatsapp')),
                ),
              const Divider(height: 32),
              const Text('Return & Exchange Policy', style: TextStyle(fontWeight: FontWeight.bold)),
              Text((d['returnPolicy'] ?? 'Not configured yet.').toString()),
              const SizedBox(height: 16),
              const Text('Shipping & Delivery Policy', style: TextStyle(fontWeight: FontWeight.bold)),
              Text((d['shippingPolicy'] ?? 'Not configured yet.').toString()),
              const SizedBox(height: 16),
              const Text('Privacy Policy', style: TextStyle(fontWeight: FontWeight.bold)),
              Text((d['privacyPolicy'] ?? 'Not configured yet.').toString()),
            ],
          );
        },
      ),
    );
  }
}

class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin — F. Ali Bros'),
        actions: [
          IconButton(
            tooltip: 'Support & Policies',
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const StoreSettingsScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout),
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddProductScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Add Product'),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: db.collection('orders').orderBy('createdAt', descending: true).snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final orders = snapshot.data!.docs;
          if (orders.isEmpty) return const Center(child: Text('No customer orders yet.'));

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: orders.length,
            itemBuilder: (context, i) {
              final doc = orders[i];
              final data = doc.data() as Map<String, dynamic>;
              final isPaid = data['paymentStatus'] == 'PAID';

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(data['customerName'] ?? 'Customer',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          Chip(
                            label: Text(isPaid ? 'PAID (Online)' : 'COD Pending',
                                style: const TextStyle(color: Colors.white, fontSize: 12)),
                            backgroundColor: isPaid ? Colors.green : Colors.orange,
                          ),
                        ],
                      ),
                      Text('Mobile: ${data['phone'] ?? ''}'),
                      Text('Address: ${data['address'] ?? ''}, PIN: ${data['pincode'] ?? ''}'),
                      Text('Total: ₹${data['totalAmount'] ?? 0}'),
                      if ((data['paymentId'] ?? '').toString().isNotEmpty)
                        Text('Payment ID: ${data['paymentId']}',
                            style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
                      const Divider(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Status: ${data['status'] ?? 'Placed'}',
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          DropdownButton<String>(
                            value: data['status'] ?? 'Placed',
                            items: const [
                              DropdownMenuItem(value: 'Placed', child: Text('Placed')),
                              DropdownMenuItem(value: 'Packed', child: Text('Packed')),
                              DropdownMenuItem(value: 'Out for Delivery', child: Text('Out for Delivery')),
                              DropdownMenuItem(value: 'Delivered', child: Text('Delivered')),
                              DropdownMenuItem(value: 'Return Requested', child: Text('Return Requested')),
                            ],
                            onChanged: (s) {
                              if (s != null) db.collection('orders').doc(doc.id).update({'status': s});
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class AddProductScreen extends StatefulWidget {
  const AddProductScreen({super.key});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _skuCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController();
  final _brandCtrl = TextEditingController();
  final _mrpCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _fabricCtrl = TextEditingController();
  final _colorCtrl = TextEditingController();
  final _imageUrlCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _careCtrl = TextEditingController();
  final _returnDaysCtrl = TextEditingController();

  final Map<String, TextEditingController> _sizeCtrls = {
    'S': TextEditingController(),
    'M': TextEditingController(),
    'L': TextEditingController(),
    'XL': TextEditingController(),
    'XXL': TextEditingController(),
    'Kids': TextEditingController(),
  };

  bool _isCodAllowed = true;
  bool _isReturnable = true;
  bool _saving = false;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final sizeStock = <String, int>{};
    _sizeCtrls.forEach((size, ctrl) {
      final qty = int.tryParse(ctrl.text.trim()) ?? 0;
      if (qty > 0) sizeStock[size] = qty;
    });

    await FirebaseFirestore.instance.collection('products').add({
      'name': _nameCtrl.text.trim(),
      'sku': _skuCtrl.text.trim(),
      'category': _categoryCtrl.text.trim(),
      'brand': _brandCtrl.text.trim(),
      'mrp': double.tryParse(_mrpCtrl.text.trim()) ?? 0,
      'price': double.tryParse(_priceCtrl.text.trim()) ?? 0,
      'fabric': _fabricCtrl.text.trim(),
      'color': _colorCtrl.text.trim(),
      'imageUrl': _imageUrlCtrl.text.trim(),
      'description': _descCtrl.text.trim(),
      'careInstructions': _careCtrl.text.trim(),
      'returnDays': int.tryParse(_returnDaysCtrl.text.trim()) ?? 7,
      'isReturnable': _isReturnable,
      'isCodAllowed': _isCodAllowed,
      'sizeStock': sizeStock,
      'isActive': true,
      'createdAt': FieldValue.serverTimestamp(),
    });

    if (!mounted) return;
    setState(() => _saving = false);
    Navigator.pop(context);
  }

  Widget _field(TextEditingController c, String label,
      {TextInputType? type, bool required = false, int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        keyboardType: type,
        maxLines: maxLines,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        validator: required ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('List New Product')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _field(_nameCtrl, 'Product Name', required: true),
            _field(_skuCtrl, 'SKU / Style Code'),
            _field(_categoryCtrl, 'Category (Indo-Western / Kurta / Khan Dress / Kids)', required: true),
            _field(_brandCtrl, 'Brand'),
            Row(children: [
              Expanded(child: _field(_mrpCtrl, 'MRP (₹)', type: TextInputType.number)),
              const SizedBox(width: 12),
              Expanded(child: _field(_priceCtrl, 'Selling Price (₹)', type: TextInputType.number, required: true)),
            ]),
            Row(children: [
              Expanded(child: _field(_fabricCtrl, 'Fabric')),
              const SizedBox(width: 12),
              Expanded(child: _field(_colorCtrl, 'Color')),
            ]),
            _field(_imageUrlCtrl, 'Image URL'),
            _field(_descCtrl, 'Description', maxLines: 3),
            _field(_careCtrl, 'Care Instructions'),
            _field(_returnDaysCtrl, 'Return Window (Days)', type: TextInputType.number),
            const Text('Size-wise Stock', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: _sizeCtrls.entries
                  .map((e) => SizedBox(
                        width: 100,
                        child: TextField(
                          controller: e.value,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(labelText: e.key, border: const OutlineInputBorder()),
                        ),
                      ))
                  .toList(),
            ),
            SwitchListTile(
              title: const Text('Allow COD'),
              value: _isCodAllowed,
              onChanged: (v) => setState(() => _isCodAllowed = v),
            ),
            SwitchListTile(
              title: const Text('Return Eligible'),
              value: _isReturnable,
              onChanged: (v) => setState(() => _isReturnable = v),
            ),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: _saving ? const CircularProgressIndicator() : const Text('Save & Publish'),
            ),
          ],
        ),
      ),
    );
  }
}

class StoreSettingsScreen extends StatefulWidget {
  const StoreSettingsScreen({super.key});

  @override
  State<StoreSettingsScreen> createState() => _StoreSettingsScreenState();
}

class _StoreSettingsScreenState extends State<StoreSettingsScreen> {
  final _phoneCtrl = TextEditingController();
  final _whatsappCtrl = TextEditingController();
  final _returnCtrl = TextEditingController();
  final _shippingCtrl = TextEditingController();
  final _privacyCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    FirebaseFirestore.instance.collection('settings').doc('store').get().then((doc) {
      if (!doc.exists) return;
      final d = doc.data()!;
      _phoneCtrl.text = d['supportPhone'] ?? '';
      _whatsappCtrl.text = d['supportWhatsApp'] ?? '';
      _returnCtrl.text = d['returnPolicy'] ?? '';
      _shippingCtrl.text = d['shippingPolicy'] ?? '';
      _privacyCtrl.text = d['privacyPolicy'] ?? '';
    });
  }

  Future<void> _save() async {
    await FirebaseFirestore.instance.collection('settings').doc('store').set({
      'supportPhone': _phoneCtrl.text.trim(),
      'supportWhatsApp': _whatsappCtrl.text.trim(),
      'returnPolicy': _returnCtrl.text.trim(),
      'shippingPolicy': _shippingCtrl.text.trim(),
      'privacyPolicy': _privacyCtrl.text.trim(),
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Settings saved.')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Support & Policies')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: _phoneCtrl, decoration: const InputDecoration(labelText: 'Support Mobile Number', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: _whatsappCtrl, decoration: const InputDecoration(labelText: 'WhatsApp Number', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: _returnCtrl, maxLines: 4, decoration: const InputDecoration(labelText: 'Return & Exchange Policy', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: _shippingCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Shipping Policy', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: _privacyCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Privacy Policy', border: OutlineInputBorder())),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: _save, child: const Text('Save Settings')),
        ],
      ),
    );
  }
}
