#include <editor/editor.h>
#include <test/bundle_index.h>

void setup_fixtures ()
{
	static std::string const TypingPairs =
		"{	name     = 'Typing Pairs';"
		"	settings = {"
		"		smartTypingPairs = ("
		"			( '(', ')' ),"
		"			( '`', '`' ),"
		"			( '“', '”' ),"
		"		);"
		"	};"
		"}";

	static std::string const SelectContent =
		"{	name     = 'Typing Pairs: Select Content';"
		"	scope    = 'attr.select-content';"
		"	settings = { smartTypingPairsSelectContent = 1; };"
		"}";

	test::bundle_index_t bundleIndex;
	bundleIndex.add(bundles::kItemTypeSettings, TypingPairs);
	bundleIndex.add(bundles::kItemTypeSettings, SelectContent);
	bundleIndex.commit();
}

static void wrap (ng::editor_t& editor, std::string const& mark, bool selectContent)
{
	editor.insert_with_pairing(mark, ng::kIndentCorrectNever, true, selectContent ? "attr.select-content" : NULL_STR);
}

void test_wrap_selects_content ()
{
	ng::buffer_t buf;
	buf.insert(0, "a word b");
	ng::editor_t editor(buf);
	editor.set_selections(ng::range_t(2, 6));

	wrap(editor, "(", true);
	OAK_ASSERT_EQ(editor.as_string(), "a (word) b");
	OAK_ASSERT_EQ(to_s(editor.ranges()), "[3-7]");
}

void test_wrap_without_setting ()
{
	ng::buffer_t buf;
	buf.insert(0, "a word b");
	ng::editor_t editor(buf);
	editor.set_selections(ng::range_t(2, 6));

	wrap(editor, "(", false);
	OAK_ASSERT_EQ(editor.as_string(), "a (word) b");
	OAK_ASSERT_EQ(to_s(editor.ranges()), "[2-8]");
}

void test_wrap_many_selections ()
{
	ng::buffer_t buf;
	buf.insert(0, "one two");
	ng::editor_t editor(buf);
	editor.set_selections(ng::ranges_t{ ng::range_t(0, 3), ng::range_t(4, 7) });

	wrap(editor, "`", true);
	OAK_ASSERT_EQ(editor.as_string(), "`one` `two`");
	OAK_ASSERT_EQ(to_s(editor.ranges()), "[1-4]&[7-10]");
}

void test_wrap_multibyte_mark ()
{
	ng::buffer_t buf;
	buf.insert(0, "word");
	ng::editor_t editor(buf);
	editor.set_selections(ng::range_t(0, 4));

	wrap(editor, "“", true);
	OAK_ASSERT_EQ(editor.as_string(), "“word”");
	OAK_ASSERT_EQ(to_s(editor.ranges()), "[3-7]");
}

void test_wrap_column_selection ()
{
	ng::buffer_t buf;
	buf.insert(0, "ab\ncd");
	ng::editor_t editor(buf);
	editor.set_selections(ng::range_t(0, 4, true));

	wrap(editor, "(", true);
	OAK_ASSERT_EQ(editor.as_string(), "(a)b\n(c)d");
	OAK_ASSERT_EQ(to_s(editor.ranges()), "[1-2]&[6-7]");
}

void test_wrap_selection_and_caret ()
{
	ng::buffer_t buf;
	buf.insert(0, "ab cd");
	ng::editor_t editor(buf);
	editor.set_selections(ng::ranges_t{ ng::range_t(0, 2), ng::range_t(3) });

	wrap(editor, "(", true);
	OAK_ASSERT_EQ(editor.as_string(), "(ab) ()cd");
	OAK_ASSERT_EQ(to_s(editor.ranges()), "[1-3]&[6]");
}

void test_wrap_no_selection ()
{
	ng::buffer_t buf;
	buf.insert(0, "ab");
	ng::editor_t editor(buf);
	editor.set_selections(ng::range_t(2));

	wrap(editor, "(", true);
	OAK_ASSERT_EQ(editor.as_string(), "ab()");
	OAK_ASSERT_EQ(to_s(editor.ranges()), "[3]");
}
