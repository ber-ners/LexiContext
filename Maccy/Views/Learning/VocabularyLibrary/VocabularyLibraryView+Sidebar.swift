import AppKit
import CoreServices.DictionaryServices
import Defaults
import SwiftUI
#if canImport(Translation)
import Translation
#endif

extension VocabularyLibraryView {
  // MARK: - Left Column (Date Switcher + Search + Filter/Sort Menus + Word List)

  func leftListColumn(
    allSnapshot: [Vocabulary],
    scopedSnapshot: [Vocabulary],
    filtered: [Vocabulary],
    activeDays: [ActiveVocabularyDay],
    displayedVocabularyId: UUID?,
    scopedUnmatchedPhraseCount: Int,
    scopedMissingMeaningVocabs: [Vocabulary],
    hasConfiguredAI: Bool
  ) -> some View {
    VStack(spacing: 8) {
      // 1. 日期范围切换控件（按天 / 全部 + 前后翻天 + 日历弹出）
      dateNavigationBar(scopedCount: scopedSnapshot.count, activeDays: activeDays)
        .padding(.horizontal, 12)
        .padding(.top, 10)

      // 2. 全站统一磨砂玻璃搜索框
      LearningSearchField(
        placeholder: dateScope.isAll ? "搜索全部词汇、释义或原句…" : "搜索当日词汇、释义或原句…",
        text: $searchText
      )
      .padding(.horizontal, 12)

      // 3. 紧凑状态筛选菜单 + 排序菜单（无横向截断）
      HStack(spacing: 6) {
        Menu {
          ForEach(VocabularyFilter.allCases) { filter in
            let badgeCount = cachedFilterCounts[filter] ?? 0
            Button {
              selectedFilter = filter
            } label: {
              if selectedFilter == filter {
                Label("\(filter.rawValue) (\(badgeCount))", systemImage: "checkmark")
              } else {
                Text("\(filter.rawValue) (\(badgeCount))")
              }
            }
          }
        } label: {
          let accent = LearningTheme.sectionAccent(for: visualStyle)
          HStack(spacing: 4) {
            Image(systemName: "line.3.horizontal.decrease.circle")
              .font(.caption)
              .foregroundStyle(selectedFilter == .all ? LearningTheme.secondaryText : accent)
            Text(selectedFilter.rawValue)
              .font(.caption.weight(selectedFilter == .all ? .regular : .semibold))
              .foregroundStyle(selectedFilter == .all ? LearningTheme.primaryText : accent)
            Text("\(cachedFilterCounts[selectedFilter] ?? 0)")
              .font(.caption2.monospacedDigit())
              .foregroundStyle(LearningTheme.secondaryText)
            Image(systemName: "chevron.down")
              .font(.system(size: 8.5, weight: .semibold))
              .foregroundStyle(LearningTheme.tertiaryText)
          }
          .padding(.horizontal, 8)
          .padding(.vertical, 4)
          .background(
            selectedFilter == .all
              ? LearningTheme.controlSurfaceFill(for: visualStyle)
              : LearningTheme.accentBadgeFill(for: visualStyle),
            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
          )
          .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
              .strokeBorder(
                selectedFilter == .all
                  ? LearningTheme.controlSurfaceBorder(for: visualStyle)
                  : LearningTheme.accentBadgeBorder(for: visualStyle),
                lineWidth: 0.75
              )
          )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()

        Spacer(minLength: 4)

        Menu {
          ForEach(VocabularySortOption.allCases) { option in
            Button {
              sortOption = option
            } label: {
              if sortOption == option {
                Label(option.rawValue, systemImage: "checkmark")
              } else {
                Text(option.rawValue)
              }
            }
          }
        } label: {
          HStack(spacing: 4) {
            Image(systemName: "arrow.up.arrow.down")
              .font(.system(size: 10))
              .foregroundStyle(LearningTheme.secondaryText)
            Text(sortOption.rawValue)
              .font(.caption)
              .foregroundStyle(LearningTheme.secondaryText)
          }
          .padding(.horizontal, 7)
          .padding(.vertical, 4)
          .background(LearningTheme.primaryText.opacity(0.04), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
      }
      .padding(.horizontal, 12)

      let showBatchExtractBanner = autoExtractWordsFromPhrases && scopedUnmatchedPhraseCount > 0
      if showBatchExtractBanner || (hasConfiguredAI && !scopedMissingMeaningVocabs.isEmpty) || batchAIStatusMessage != nil {
        HStack(spacing: 6) {
          if isBatchEnrichingAI {
            ProgressView()
              .controlSize(.mini)
            Text(batchAIStatusMessage ?? "正在 AI 补全…")
              .font(.caption2)
              .foregroundStyle(LearningTheme.secondaryText)
              .lineLimit(1)
            Spacer(minLength: 4)
          } else if let statusMsg = batchAIStatusMessage {
            Image(systemName: "sparkles")
              .font(.system(size: 10, weight: .semibold))
              .foregroundStyle(LearningTheme.brandPink)
            Text(statusMsg)
              .font(.caption2)
              .foregroundStyle(LearningTheme.secondaryText)
              .lineLimit(1)
            Spacer(minLength: 4)
            Button {
              batchAIStatusMessage = nil
            } label: {
              Image(systemName: "xmark")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(LearningTheme.tertiaryText)
            }
            .buttonStyle(.plain)
          } else {
            Text(showBatchExtractBanner ? "\(scopedUnmatchedPhraseCount) 条短语可拆词" : "\(scopedMissingMeaningVocabs.count) 条待补充释义")
              .font(.caption2)
              .foregroundStyle(LearningTheme.secondaryText)
              .lineLimit(1)
            Spacer(minLength: 4)
            if hasConfiguredAI && !scopedMissingMeaningVocabs.isEmpty {
              Button {
                startBatchAIEnrichment(for: scopedMissingMeaningVocabs)
              } label: {
                Label("AI 补全", systemImage: "sparkles")
              }
              .buttonStyle(.bordered)
              .controlSize(.mini)
            }
            if showBatchExtractBanner {
              Button("整理") {
                showBatchExtractSheet = true
              }
              .buttonStyle(.bordered)
              .controlSize(.mini)
            }
          }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(LearningTheme.controlSurfaceFill(for: visualStyle), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: 7, style: .continuous)
            .strokeBorder(LearningTheme.controlSurfaceBorder(for: visualStyle), lineWidth: 0.75)
        )
        .padding(.horizontal, 12)
      }

      Divider()
        .opacity(0.5)

      // 4. 词表主体或友好空状态（使用 ScrollView + LazyVStack 彻底摆脱系统蓝底框选与强行白字覆盖）
      if filtered.isEmpty {
        leftColumnEmptyState(
          allSnapshot: allSnapshot,
          scopedSnapshot: scopedSnapshot,
          activeDays: activeDays
        )
      } else if dateScope.isAll && sortOption == .recent {
        let groups = cachedDayGroups
        ScrollViewReader { scrollProxy in
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
              ForEach(groups) { group in
                HStack {
                  Text(group.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LearningTheme.primaryText.opacity(0.68))
                  Spacer()
                  Text("\(group.items.count) 词")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(LearningTheme.primaryText.opacity(0.45))
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 2)

                ForEach(group.items, id: \.id) { vocab in
                  vocabularyListRow(vocab: vocab, isSelected: displayedVocabularyId == vocab.id)
                    .id(vocab.id)
                }
              }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
          }
          .scrollIndicators(.hidden)
          .onChange(of: selectedVocabularyId) { _, newId in
            if let newId {
              withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
                scrollProxy.scrollTo(newId)
              }
            }
          }
        }
      } else {
        ScrollViewReader { scrollProxy in
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
              ForEach(filtered, id: \.id) { vocab in
                vocabularyListRow(vocab: vocab, isSelected: displayedVocabularyId == vocab.id)
                  .id(vocab.id)
              }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
          }
          .scrollIndicators(.hidden)
          .onChange(of: selectedVocabularyId) { _, newId in
            if let newId {
              withAnimation(LearningMotion.resolve(LearningMotion.snappy, reduceMotion: reduceMotion)) {
                scrollProxy.scrollTo(newId)
              }
            }
          }
        }
      }
    }
  }

  func dateNavigationBar(scopedCount: Int, activeDays: [ActiveVocabularyDay]) -> some View {
    let modeBinding = Binding<VocabularyDateMode>(
      get: { dateScope.isAll ? .all : .byDay },
      set: { newMode in
        switch newMode {
        case .byDay:
          if dateScope.isAll { dateScope = .day(todayStart) }
        case .all:
          dateScope = .all
        }
      }
    )
    return VStack(spacing: 6) {
      HStack(spacing: 6) {
        LearningSegmentedControl(
          options: VocabularyDateMode.allCases,
          selection: modeBinding,
          title: \.rawValue
        )

        Spacer(minLength: 4)

        if case .day(let selectedDay) = dateScope, !calendar.isDateInToday(selectedDay) {
          Button("今天") {
            dateScope = .day(todayStart)
          }
          .buttonStyle(.bordered)
          .controlSize(.mini)
          .accessibilityLabel("回到今天")
        }
      }

      if case .day(let selectedDay) = dateScope {
        let isToday = calendar.isDateInToday(selectedDay)
        HStack(spacing: 4) {
          Button {
            if let prev = calendar.date(byAdding: .day, value: -1, to: selectedDay) {
              dateScope = .day(calendar.startOfDay(for: prev))
            }
          } label: {
            Image(systemName: "chevron.left")
              .font(.system(size: 11, weight: .semibold))
              .frame(width: 26, height: 26)
              .background(LearningTheme.primaryText.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .foregroundStyle(LearningTheme.primaryText.opacity(0.75))
          .accessibilityLabel("前一天")

          Button {
            showDatePickerPopover.toggle()
          } label: {
            HStack(spacing: 5) {
              Image(systemName: "calendar")
                .font(.caption2)
                .foregroundStyle(LearningTheme.sectionAccent(for: visualStyle))
              Text(Self.shortDayTitle(for: selectedDay, calendar: calendar))
                .font(.caption.weight(.semibold))
                .foregroundStyle(LearningTheme.primaryText)
                .lineLimit(1)
              Text("(\(scopedCount)词)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(LearningTheme.secondaryText)
              Image(systemName: "chevron.down")
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(LearningTheme.tertiaryText)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4.5)
            .padding(.horizontal, 6)
            .background(LearningTheme.controlSurfaceFill(for: visualStyle), in: RoundedRectangle(cornerRadius: 6.5, style: .continuous))
            .overlay(
              RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                .strokeBorder(LearningTheme.controlSurfaceBorder(for: visualStyle), lineWidth: 0.75)
            )
          }
          .buttonStyle(.plain)
          .popover(isPresented: $showDatePickerPopover, arrowEdge: .bottom) {
            VocabularyDatePickerPopover(
              selectedDay: selectedDay,
              activeDays: activeDays,
              onSelectDay: { day in
                dateScope = .day(calendar.startOfDay(for: day))
              }
            )
          }

          Button {
            guard !isToday else { return }
            if let next = calendar.date(byAdding: .day, value: 1, to: selectedDay) {
              let normalized = calendar.startOfDay(for: next)
              dateScope = .day(min(normalized, todayStart))
            }
          } label: {
            Image(systemName: "chevron.right")
              .font(.system(size: 11, weight: .semibold))
              .frame(width: 26, height: 26)
              .background(LearningTheme.primaryText.opacity(isToday ? 0.025 : 0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .foregroundStyle(isToday ? AnyShapeStyle(LearningTheme.tertiaryText) : AnyShapeStyle(LearningTheme.primaryText.opacity(0.75)))
          .disabled(isToday)
          .accessibilityLabel("后一天")
        }
      }
    }
  }


  func vocabularyListRow(vocab: Vocabulary, isSelected: Bool) -> some View {
    let timeText = cachedTrailingMetaByVocabId[vocab.id] ?? "\(vocab.encounterCount)次"

    return Button {
      selectedVocabularyId = vocab.id
    } label: {
      VocabularyRowView(
        vocabulary: vocab,
        trailingMeta: timeText,
        isSelected: isSelected
      )
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .contextMenu {
      Button("朗读发音 (⌘R)") {
        let token = "word:\(vocab.id.uuidString):\(speech.preferredAccent.rawValue)"
        speech.toggleSpeak(vocab.displayWord, accent: speech.preferredAccent, rate: SpeechSynthesizerService.normalRate, token: token)
      }
      if apiKeyStore.hasConfiguredKey {
        Button("AI 生成释义") {
          Task {
            _ = try? await repository.enrichVocabularyWithAI(vocab)
          }
        }
      }
      Button("匹配 / 切换词库…") {
        bindingTargetVocabulary = vocab
      }
      if !vocab.isMastered {
        Button("标记已掌握") {
          repository.markAsMastered(vocab)
        }
      }
      Divider()
      Button("删除词汇", role: .destructive) {
        if selectedVocabularyId == vocab.id { selectedVocabularyId = nil }
        repository.deleteVocabulary(vocab)
      }
    }
  }

  @ViewBuilder
  func leftColumnEmptyState(
    allSnapshot: [Vocabulary],
    scopedSnapshot: [Vocabulary],
    activeDays: [ActiveVocabularyDay]
  ) -> some View {
    let hasSearchOrFilter = !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedFilter != .all

    VStack(spacing: 12) {
      Spacer()

      Image(systemName: hasSearchOrFilter ? "magnifyingglass" : "calendar.badge.clock")
        .font(.system(size: 26))
        .foregroundStyle(LearningTheme.tertiaryText)

      if hasSearchOrFilter {
        Text("没有匹配的词汇")
          .font(.subheadline.weight(.semibold))
        Text("尝试清空搜索关键词或切换状态筛选。")
          .font(.caption)
          .foregroundStyle(LearningTheme.secondaryText)
          .multilineTextAlignment(.center)
        Button("重置筛选") {
          searchText = ""
          selectedFilter = .all
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
      } else if case .day(let day) = dateScope {
        let dayLabel = calendar.isDateInToday(day) ? "今天" : Self.shortDayTitle(for: day, calendar: calendar)
        Text("\(dayLabel)暂无捕获单词")
          .font(.subheadline.weight(.semibold))
        Text("在任意应用中划词按 ⌘⇧L 或复制英文即可自动收录。")
          .font(.caption)
          .foregroundStyle(LearningTheme.secondaryText)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 12)

        VStack(spacing: 7) {
          if let nearest = repository.mostRecentActiveDay(excluding: day, from: allSnapshot, calendar: calendar) {
            Button {
              dateScope = .day(nearest.date)
            } label: {
              Text("切换到 \(Self.shortDayTitle(for: nearest.date, calendar: calendar)) (\(nearest.count)词)")
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
          }

          if !allSnapshot.isEmpty {
            Button {
              dateScope = .all
            } label: {
              Text("查看全部历史词汇 (\(allSnapshot.count))")
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
          }

          Button {
            showQuickCaptureSheet = true
          } label: {
            Text("+ 收录单词")
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
      } else {
        Text("词汇库还是空的")
          .font(.subheadline.weight(.semibold))
        Text("划词按 ⌘⇧L 静默捕获，或点击右上角手动收录第一个单词。")
          .font(.caption)
          .foregroundStyle(LearningTheme.secondaryText)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 12)
        Button("+ 收录单词") {
          showQuickCaptureSheet = true
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.small)
      }

      Spacer()
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

}
