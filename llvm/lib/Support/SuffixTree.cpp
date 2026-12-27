//===- llvm/Support/SuffixTree.cpp - Implement Suffix Tree ------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file implements the Suffix Tree class.
//
//===----------------------------------------------------------------------===//

#include "llvm/Support/SuffixTree.h"
#include "llvm/Support/Allocator.h"
#include "llvm/Support/Casting.h"
#include "llvm/Support/SuffixTreeNode.h"

using namespace llvm;

/// \returns the number of elements in the substring associated with \p N.
static size_t numElementsInSubstring(const SuffixTreeNode *N) {
  assert(N && "Got a null node?");
  if (auto *Internal = dyn_cast<SuffixTreeInternalNode>(N))
    if (Internal->isRoot())
      return 0;
  return N->getEndIdx() - N->getStartIdx() + 1;
}

SuffixTree::SuffixTree(const ArrayRef<unsigned> &Str,
                       bool OutlinerLeafDescendants)
    : Str(Str), OutlinerLeafDescendants(OutlinerLeafDescendants) {
  Root = insertRoot();
  Active.Node = Root;

  // Keep track of the number of suffixes we have to add of the current
  // prefix.
  unsigned SuffixesToAdd = 0;

  // Construct the suffix tree iteratively on each prefix of the string.
  // PfxEndIdx is the end index of the current prefix.
  // End is one past the last element in the string.
  for (unsigned PfxEndIdx = 0, End = Str.size(); PfxEndIdx < End; PfxEndIdx++) {
    SuffixesToAdd++;
    LeafEndIdx = PfxEndIdx; // Extend each of the leaves.
    SuffixesToAdd = extend(PfxEndIdx, SuffixesToAdd);
  }

  if (OutlinerLeafDescendants && !Str.empty()) {
    // Each completed extension added one leaf. The remaining suffixes are
    // implicit if the input did not end in a unique terminator.
    LeafNodes.reserve(Str.size() - SuffixesToAdd);
    setLeafNodes();
  }
}

SuffixTreeNode *SuffixTree::insertLeaf(SuffixTreeInternalNode &Parent,
                                       unsigned StartIdx, unsigned Edge) {
  assert(StartIdx <= LeafEndIdx && "String can't start after it ends!");
  auto *N = new (LeafNodeAllocator.Allocate())
      SuffixTreeLeafNode(StartIdx, &LeafEndIdx);
  // The incoming edge starts after the prefix spelled by the parent.
  // Extending the leaf or splitting an edge never changes the suffix start.
  unsigned SuffixIdx = StartIdx - Parent.getConcatLen();
  N->setSuffixIdx(SuffixIdx);
  N->setConcatLen(Str.size() - SuffixIdx);
  Parent.Children[Edge] = N;
  return N;
}

SuffixTreeInternalNode *
SuffixTree::insertInternalNode(SuffixTreeInternalNode *Parent,
                               unsigned StartIdx, unsigned EndIdx,
                               unsigned Edge) {
  assert(StartIdx <= EndIdx && "String can't start after it ends!");
  assert(!(!Parent && StartIdx != SuffixTreeNode::EmptyIdx) &&
         "Non-root internal nodes must have parents!");
  auto *N = new (InternalNodeAllocator.Allocate())
      SuffixTreeInternalNode(StartIdx, EndIdx, Root);
  if (Parent) {
    // Splitting an edge preserves the path length of the old child.
    N->setConcatLen(Parent->getConcatLen() + (EndIdx - StartIdx + 1));
    Parent->Children[Edge] = N;
  }
  return N;
}

SuffixTreeInternalNode *SuffixTree::insertRoot() {
  return insertInternalNode(/*Parent = */ nullptr, SuffixTreeNode::EmptyIdx,
                            SuffixTreeNode::EmptyIdx, /*Edge = */ 0);
}

void SuffixTree::setLeafNodes() {
  SmallVector<SuffixTreeNode *> ToVisit{Root};
  while (!ToVisit.empty()) {
    SuffixTreeNode *Node = ToVisit.pop_back_val();
    if (auto *Leaf = dyn_cast<SuffixTreeLeafNode>(Node)) {
      Leaf->setLeftLeafIdx(LeafNodes.size());
      Leaf->setRightLeafIdx(LeafNodes.size());
      LeafNodes.push_back(Leaf);
      continue;
    }

    // Record the start on entry and revisit the node after its children.
    // DFS appends exactly the leaves of this subtree between the two visits.
    auto *Internal = cast<SuffixTreeInternalNode>(Node);
    if (Internal->getLeftLeafIdx() != SuffixTreeNode::EmptyIdx) {
      assert(Internal->getLeftLeafIdx() < LeafNodes.size());
      Internal->setRightLeafIdx(LeafNodes.size() - 1);
      continue;
    }

    Internal->setLeftLeafIdx(LeafNodes.size());
    ToVisit.push_back(Internal);
    for (auto &Child : Internal->Children)
      ToVisit.push_back(Child.second);
  }
}

unsigned SuffixTree::extend(unsigned EndIdx, unsigned SuffixesToAdd) {
  SuffixTreeInternalNode *NeedsLink = nullptr;

  while (SuffixesToAdd > 0) {

    // Are we waiting to add anything other than just the last character?
    if (Active.Len == 0) {
      // If not, then say the active index is the end index.
      Active.Idx = EndIdx;
    }

    assert(Active.Idx <= EndIdx && "Start index can't be after end index!");

    // The first character in the current substring we're looking at.
    unsigned FirstChar = Str[Active.Idx];

    // Have we inserted anything starting with FirstChar at the current node?
    if (auto It = Active.Node->Children.find(FirstChar);
        It == Active.Node->Children.end()) {
      // If not, then we can just insert a leaf and move to the next step.
      insertLeaf(*Active.Node, EndIdx, FirstChar);

      // The active node is an internal node, and we visited it, so it must
      // need a link if it doesn't have one.
      if (NeedsLink) {
        NeedsLink->setLink(Active.Node);
        NeedsLink = nullptr;
      }
    } else {
      // There's a match with FirstChar, so look for the point in the tree to
      // insert a new node.
      SuffixTreeNode *NextNode = It->second;

      unsigned SubstringLen = numElementsInSubstring(NextNode);

      // Is the current suffix we're trying to insert longer than the size of
      // the child we want to move to?
      if (Active.Len >= SubstringLen) {
        // If yes, then consume the characters we've seen and move to the next
        // node.
        assert(isa<SuffixTreeInternalNode>(NextNode) &&
               "Expected an internal node?");
        Active.Idx += SubstringLen;
        Active.Len -= SubstringLen;
        Active.Node = cast<SuffixTreeInternalNode>(NextNode);
        continue;
      }

      // Otherwise, the suffix we're trying to insert must be contained in the
      // next node we want to move to.
      unsigned LastChar = Str[EndIdx];

      // Is the string we're trying to insert a substring of the next node?
      if (Str[NextNode->getStartIdx() + Active.Len] == LastChar) {
        // If yes, then we're done for this step. Remember our insertion point
        // and move to the next end index. At this point, we have an implicit
        // suffix tree.
        if (NeedsLink && !Active.Node->isRoot()) {
          NeedsLink->setLink(Active.Node);
          NeedsLink = nullptr;
        }

        Active.Len++;
        break;
      }

      // The string we're trying to insert isn't a substring of the next node,
      // but matches up to a point. Split the node.
      //
      // For example, say we ended our search at a node n and we're trying to
      // insert ABD. Then we'll create a new node s for AB, reduce n to just
      // representing C, and insert a new leaf node l to represent d. This
      // allows us to ensure that if n was a leaf, it remains a leaf.
      //
      //   | ABC  ---split--->  | AB
      //   n                    s
      //                     C / \ D
      //                      n   l

      // The node s from the diagram
      SuffixTreeInternalNode *SplitNode = insertInternalNode(
          Active.Node, NextNode->getStartIdx(),
          NextNode->getStartIdx() + Active.Len - 1, FirstChar);

      // Insert the new node representing the new substring into the tree as
      // a child of the split node. This is the node l from the diagram.
      insertLeaf(*SplitNode, EndIdx, LastChar);

      // Make the old node a child of the split node and update its start
      // index. This is the node n from the diagram.
      NextNode->incrementStartIdx(Active.Len);
      SplitNode->Children[Str[NextNode->getStartIdx()]] = NextNode;

      // SplitNode is an internal node, update the suffix link.
      if (NeedsLink)
        NeedsLink->setLink(SplitNode);

      NeedsLink = SplitNode;
    }

    // We've added something new to the tree, so there's one less suffix to
    // add.
    SuffixesToAdd--;

    if (Active.Node->isRoot()) {
      if (Active.Len > 0) {
        Active.Len--;
        Active.Idx = EndIdx - SuffixesToAdd + 1;
      }
    } else {
      // Start the next phase at the next smallest suffix.
      Active.Node = Active.Node->getLink();
    }
  }

  return SuffixesToAdd;
}

void SuffixTree::RepeatedSubstringIterator::advance() {
  while (!InternalNodesToVisit.empty()) {
    auto *Curr = InternalNodesToVisit.pop_back_val();
    unsigned Length = Curr->getConcatLen();
    RS.StartIndices.clear();

    // Queue internal children even for a prefix below the length threshold.
    // In direct-child mode collect the starts in the same pass.
    for (auto &Child : Curr->Children) {
      if (auto *Internal = dyn_cast<SuffixTreeInternalNode>(Child.second))
        InternalNodesToVisit.push_back(Internal);
      else if (!OutlinerLeafDescendants && Length >= MinLength)
        RS.StartIndices.push_back(
            cast<SuffixTreeLeafNode>(Child.second)->getSuffixIdx());
    }

    if (Length < MinLength)
      continue;

    if (OutlinerLeafDescendants) {
      unsigned First = Curr->getLeftLeafIdx();
      unsigned Last = Curr->getRightLeafIdx();
      RS.StartIndices.reserve(Last - First + 1);
      for (unsigned I = First; I <= Last; ++I)
        RS.StartIndices.push_back(LeafNodes[I]->getSuffixIdx());
    }

    if (RS.StartIndices.size() < 2)
      continue;

    N = Curr;
    RS.Length = Length;
    return;
  }

  N = nullptr;
  RS = RepeatedSubstring();
}
