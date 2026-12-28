import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/widgets/state_views.dart';
import '../data/course_repository.dart';
import '../domain/course.dart';
import 'course_card.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  String _search = '';
  String? _category;
  bool _onlyWishlist = false;
  bool _isRefreshing = true;
  Object? _refreshError;

  @override
  void initState() {
    super.initState();
    Future.microtask(_refresh);
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() {
      _isRefreshing = true;
      _refreshError = null;
    });
    Object? failure;
    try {
      await ref.read(courseRepositoryProvider).refreshCatalog();
    } on ApiException catch (error) {
      failure = error;
    }
    if (!mounted) return;
    setState(() {
      _isRefreshing = false;
      _refreshError = failure;
    });
  }

  bool _matches(CourseOverview overview) {
    final course = overview.course;
    final query = _search.trim().toLowerCase();
    return (_category == null || course.category == _category) &&
        (!_onlyWishlist || overview.isBookmarked) &&
        (query.isEmpty ||
            course.title.toLowerCase().contains(query) ||
            course.instructorName.toLowerCase().contains(query));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Explore')),
    body: ref
        .watch(catalogProvider)
        .when(
          loading: () => const LoadingView(),
          error: (error, _) => MessageView.error(error),
          data: _buildCatalog,
        ),
  );

  Widget _buildCatalog(List<CourseOverview> courses) {
    if (courses.isEmpty) {
      if (_isRefreshing) return const LoadingView();
      final error = _refreshError;
      return error == null
          ? MessageView(
              icon: Icons.school_outlined,
              title: 'No courses yet',
              actionLabel: 'Refresh',
              onAction: _refresh,
            )
          : MessageView.error(error, onRetry: _refresh);
    }

    final categories = {for (final item in courses) item.course.category};
    final visible = courses.where(_matches).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            textInputAction: TextInputAction.search,
            onChanged: (value) => setState(() => _search = value),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'Search courses or teachers',
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            spacing: 8,
            children: [
              FilterChip(
                label: const Text('Wishlist'),
                selected: _onlyWishlist,
                onSelected: (value) => setState(() => _onlyWishlist = value),
              ),
              for (final category in categories)
                FilterChip(
                  label: Text(category),
                  selected: _category == category,
                  onSelected: (value) =>
                      setState(() => _category = value ? category : null),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: visible.isEmpty
                ? ListView(
                    children: const [
                      SizedBox(height: 80),
                      MessageView(
                        icon: Icons.search_off_rounded,
                        title: 'No matching courses',
                        message: 'Try another word or remove a filter.',
                      ),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: visible.length,
                    itemBuilder: (context, index) {
                      final overview = visible[index];
                      return CourseCard(
                        key: ValueKey(overview.course.id),
                        overview: overview,
                        onBookmark: () => ref
                            .read(courseRepositoryProvider)
                            .setBookmarked(
                              overview.course.id,
                              value: !overview.isBookmarked,
                            ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}
