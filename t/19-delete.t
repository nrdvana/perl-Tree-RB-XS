#!/usr/bin/env perl
use FindBin;
use lib "$FindBin::RealBin/lib";
use Test2WithExplain;
use Tree::RB::XS;
use Time::HiRes 'time';

# Perform a sequence of edits on both a hash and the tree, then
# assert that they contain the same list.

my @edits= (
	{ add => [qw( a b c d e f )] },
	{ del => [qw( a x )] },
	{ add => [qw( x y z )] },
	{ del => [qw( d y f )] },
	{ del2 => ['c','f'] },
	{ del2 => ['c','f'] },
	{ add => [qw( d e )] },
	{ del2 => ['c','x'] },
);

my %hash;
my $tree= Tree::RB::XS->new;

for (0 .. $#edits) {
	my $add= $edits[$_]{add} || [];
	my $del= $edits[$_]{del} || [];
	my $del2= $edits[$_]{del2};
	for (@$add) {
		$tree->put($_ => $_);
		$hash{$_}= $_;
	}
	for (@$del) {
		$tree->delete($_);
		delete $hash{$_};
	}
	if ($del2) {
		$tree->delete(@$del2);
		delete $hash{$_} for grep { $_ ge $del2->[0] && $_ le $del2->[1] } keys %hash;
	}
	my @keys;
	for (my $node= $tree->min; $node; $node= $node->next) {
		push @keys, $node->key;
	}
	note join ' ', @keys;
	is( \@keys, [ sort keys %hash ], "keys after edit $_" );
}
undef $tree;

subtest delete_missing_key => sub {
	my $tree= Tree::RB::XS->new(kv => [ map +($_,$_), qw( a c e ) ]);
	is( $tree->delete('b'), 0, 'delete missing key' );
	is( $tree->delete('d'), 0, 'delete missing key' );
	is( [ $tree->keys ], [qw( a c e )], 'neighbors not deleted' );
};

subtest delete_root_of_256 => sub {
	# The root node's subtree count is the size of the tree.  A count which is a
	# multiple of 256 was once mistaken for "not in the tree" when bool is a char.
	for my $size (255, 256, 257, 512) {
		my $tree= Tree::RB::XS->new(compare_fn => 'int', kv => [ map +($_,$_), 1..$size ]);
		my $root= $tree->root_node;
		is( $root->count, $size, "root count $size" );
		is( $tree->delete($root->key), 1, "delete root of $size" );
		is( $tree->size, $size-1, 'size' );
		is( $root->tree, undef, 'root no longer in tree' );
		$tree->_assert_structure;
	}
};

subtest delete_by_node => sub {
	my $tree= Tree::RB::XS->new(compare_fn => 'int', kv => [ map +($_,$_), 1..10 ]);
	is( $tree->delete($tree->get_node(5)), 1, 'delete one node' );
	is( [ $tree->keys ], [ 1..4, 6..10 ], 'node 5 removed' );
	is( $tree->delete($tree->get_node(3), $tree->get_node(7)), 4, 'delete node range' );
	is( [ $tree->keys ], [ 1, 2, 8, 9, 10 ], 'nodes 3..7 removed' );
	is( $tree->delete(2, $tree->get_node(9)), 3, 'delete key to node' );
	is( $tree->delete($tree->get_node(10), $tree->get_node(1)), 0, 'reversed range deletes nothing' );
	is( $tree->delete(5), 0, 'delete missing key deletes nothing' );
	is( [ $tree->keys ], [ 1, 10 ], 'remaining' );
	my $pruned= $tree->get_node(1);
	$pruned->prune;
	ok( !eval { $tree->delete($pruned); 1 }, 'delete pruned node dies' );
	$tree->_assert_structure;
};

done_testing;
