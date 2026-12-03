import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/routes/slide_page_route.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'licenses_page.g.dart';

@Riverpod(keepAlive: true)
FutureOr<Map<String, Iterable<LicenseEntry>>> licenseRegistry(Ref ref) async {
  final data = await LicenseRegistry.licenses.fold<LicenseData>(
    LicenseData(),
    (prev, license) => prev..add(license),
  );
  return data.toMap();
}

class LicenseData {
  final _packages = <String>{};
  final _licenses = <LicenseEntry>[];

  void add(LicenseEntry entry) {
    _packages.addAll(entry.packages);
    _licenses.add(entry);
  }

  /// Licenses by package, packages sorted by name. The lists are built
  /// once here, not again whenever the pages read them.
  Map<String, Iterable<LicenseEntry>> toMap() => {
    for (final package in _packages.sorted())
      package: _licenses.where((e) => e.packages.contains(package)).toList(),
  };
}

@RoutePage()
class LicensesPage extends ConsumerWidget {
  const LicensesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registry = ref.watch(licenseRegistryProvider);
    return Scaffold(
      appBar: AppBar(title: Text(context.t.ossLicense)),
      body: SafeArea(
        child: registry.maybeWhen(
          data: (data) {
            final packages = data.entries.toList();
            return ListView.builder(
              padding: EdgeInsets.zero,
              itemCount: packages.length,
              itemBuilder: (context, index) {
                final MapEntry(key: packageName, value: packageLicenses) =
                    packages[index];
                final count = packageLicenses.length;
                return ListTile(
                  title: Text(packageName),
                  subtitle: Text(context.t.license.counted(n: count)),
                  onTap: () {
                    PackageLicenses.display(
                      context: context,
                      packageLicenses: packageLicenses,
                      packageName: packageName,
                    );
                  },
                );
              },
            );
          },
          orElse: () => const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 32),
              child: LinearProgressIndicator(),
            ),
          ),
        ),
      ),
    );
  }
}

class PackageLicenses extends StatelessWidget {
  const PackageLicenses({
    super.key,
    required this.packageName,
    required this.packageLicenses,
  });

  final String packageName;
  final Iterable<LicenseEntry> packageLicenses;

  @override
  Widget build(BuildContext context) {
    final count = packageLicenses.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t.license.title(n: count)),
        centerTitle: true,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(32),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Text(context.t.license.package(name: packageName)),
          ),
        ),
      ),
      body: ListView.separated(
        itemCount: packageLicenses.length,
        padding: const EdgeInsets.all(22),
        itemBuilder: (context, index) {
          final license = packageLicenses.elementAt(index);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final p in license.paragraphs)
                if (p.indent == LicenseParagraph.centeredIndent)
                  Padding(
                    padding: const EdgeInsets.only(top: 16.0),
                    child: Text(p.text, textAlign: TextAlign.center),
                  )
                else
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      top: 8.0,
                      start: 16.0 * p.indent,
                    ),
                    child: Text(p.text),
                  ),
            ],
          );
        },
        separatorBuilder: (context, index) {
          return Container(
            margin: const EdgeInsets.symmetric(vertical: 32),
            child: SizedBox(
              width: 72,
              height: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(color: context.colorScheme.primary),
              ),
            ),
          );
        },
      ),
    );
  }

  static void display({
    required BuildContext context,
    required String packageName,
    required Iterable<LicenseEntry> packageLicenses,
  }) {
    context.navigator.push(
      SlidePageRoute(
        builder: (context) => PackageLicenses(
          packageName: packageName,
          packageLicenses: packageLicenses,
        ),
      ),
    );
  }
}
