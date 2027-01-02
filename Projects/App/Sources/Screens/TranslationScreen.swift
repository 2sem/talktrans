//
//  TranslationScreen.swift
//  talktrans
//
//  Created by 영준 이 on 11/9/25.
//  Copyright © 2025 leesam. All rights reserved.
//

import SwiftUI
import Translation
import SwiftData

struct TranslationScreen: View {
	@StateObject private var viewModel: TranslationViewModel
	@StateObject private var speechViewModel = SpeechRecognitionViewModel()
	@EnvironmentObject private var reviewManager: ReviewManager
	@EnvironmentObject private var adManager: SwiftUIAdManager
	@Environment(\.modelContext) private var modelContext
	@Environment(\.verticalSizeClass) private var verticalSizeClass
	@State private var showSpeechRecognition = false
	@State private var showHistory = false
	@State private var showAdFreeToast = false
	@State private var adFreeToastTask: Task<Void, Never>?
	@State private var lastHandledTranslationID: UUID?
	@State private var isTableModePresented = false
	@State private var lastTableModeTranslationInput = ""
	@State private var speechDraftText = ""
	@FocusState private var isInputFocused: Bool

	private let topContentPadding: CGFloat = 12

	init() {
		// TranslationSession will be created dynamically in TranslationViewModel
		// when translate button is pressed
		_viewModel = StateObject(wrappedValue: TranslationViewModel())
	}

	var body: some View {
		let sessionBindingRequestID = viewModel.sessionBindingRequestID

		ZStack {
			LinearGradient(
				colors: [
					.duoBackground,
					.duoBackground,
					.duoThemAccent.opacity(0.08),
					.duoYouAccent.opacity(0.06)
				],
				startPoint: .topLeading,
				endPoint: .bottomTrailing
			)
			.ignoresSafeArea()

			if isTableModePresented {
				DuoTableModeView(
					sourceText: viewModel.nativeText,
					translatedText: viewModel.translatedText,
					sourceLocale: viewModel.nativeLocale,
					targetLocale: viewModel.translatedLocale,
					onExit: {
						isTableModePresented = false
					},
					onSpeakToReply: {
						presentSpeechRecognition()
					},
					onSwap: {
						viewModel.swapLanguages()
					}
				)
				.transition(.scale)
			} else {
				Group {
					if usesCompactHeightLayout {
						normalLandscapeContent
					} else {
						normalPortraitContent
					}
				}
				.transition(.scale)
			}

			if showAdFreeToast {
				adFreeToastView
			}
		}
		.statusBarHidden(isTableModePresented)
		.onChange(of: viewModel.lastCompletedTranslationID) { _, newValue in
			guard let translationID = newValue else { return }
			guard translationID != lastHandledTranslationID else { return }
			lastHandledTranslationID = translationID
			reviewManager.show()
			saveTranslationEntry()
		}
		.onChange(of: viewModel.nativeText) { _, _ in
			translateTableModeInputIfNeeded()
		}
		.onChange(of: showSpeechRecognition) { _, isPresented in
			guard !isPresented else { return }
			translateTableModeInputIfNeeded()
		}
		.animation(.easeInOut, value: isTableModePresented)
		.animation(.easeInOut(duration: 0.3), value: showAdFreeToast)
		.onDisappear {
			adFreeToastTask?.cancel()
		}
		.translationTask(viewModel.translationConfiguration) { [sessionBindingRequestID] session in
			await viewModel.setTranslationSession(session, for: sessionBindingRequestID)
		}
		.fullScreenCover(isPresented: $showSpeechRecognition) {
			SpeechRecognitionScreen(
				viewModel: speechViewModel,
				text: $speechDraftText,
				sourceLocale: viewModel.nativeLocale,
				targetLocale: viewModel.translatedLocale,
				processTitle: "Use & translate",
				onProcess: {
					processRecognizedSpeech()
				},
				onCancel: {
					showSpeechRecognition = false
				}
			)
		}
		.sheet(isPresented: $showHistory) {
			HistoryScreen { sourceText, translatedText, sourceLang, targetLang in
				applyRetranslate(sourceText: sourceText, translatedText: translatedText, sourceLang: sourceLang, targetLang: targetLang)
			}
		}
	}

	// MARK: - Normal Mode Layout

	private var usesCompactHeightLayout: Bool {
		verticalSizeClass == .compact
	}

	private var normalPortraitContent: some View {
		VStack(spacing: 8) {
			normalHeader
				.padding(.horizontal, 18)
				.padding(.top, topContentPadding)

			normalModeSelector
				.padding(.horizontal, 16)

			if !isInputFocused {
				translatedOutputCard
					.frame(maxHeight: .infinity)
					.layoutPriority(1)
					.padding(.horizontal, 16)
			}

			bannerAd

			nativeInputCard
				.frame(maxHeight: .infinity)
				.layoutPriority(1)
				.padding(.horizontal, 16)

			actionButtons
				.padding(.horizontal, 16)
				.padding(.bottom, 8)

			errorMessageView
				.padding(.horizontal, 16)
		}
		.safeAreaPadding(.bottom, 12)
		.onTapGesture {
			isInputFocused = false
		}
	}

	private var normalLandscapeContent: some View {
		GeometryReader { proxy in
			let horizontalPadding: CGFloat = 16
			let contentSpacing: CGFloat = 14
			let sideWidth = min(max(proxy.size.width * 0.34, 320), 430)
			let actionHeight: CGFloat = 56

			VStack(spacing: 8) {
				HStack(alignment: .top, spacing: contentSpacing) {
					translatedOutputCard
						.frame(maxWidth: .infinity, maxHeight: .infinity)
						.layoutPriority(2)

					VStack(spacing: 14) {
						nativeInputCard
							.frame(maxHeight: .infinity)
							.layoutPriority(1)

						landscapeActionButtons
							.frame(height: actionHeight)

						errorMessageView
					}
					.frame(width: sideWidth)
					.frame(maxHeight: .infinity)
				}
				.padding(.horizontal, horizontalPadding)
				.layoutPriority(1)

				bannerAd
			}
			.safeAreaPadding(.top, 12)
			.safeAreaPadding(.bottom, 8)
			.onTapGesture {
				isInputFocused = false
			}
		}
	}

	private var normalHeader: some View {
		DuoHeaderView(
			onHistoryTapped: { showHistory = true },
			onAdFreeActivated: { presentAdFreeToast() }
		)
	}

	private var normalModeSelector: some View {
		DuoModeSelectorView(
			isSpeechSelected: showSpeechRecognition,
			onTypeTapped: { showSpeechRecognition = false },
			onSpeakTapped: { presentSpeechRecognition() }
		)
	}

	private var translatedOutputCard: some View {
		TranslationOutputView(
			text: viewModel.translatedText,
			locale: viewModel.translatedLocale,
			sourceLocale: viewModel.nativeLocale,
			availableLocales: viewModel.supportedTargetLocales,
			placeholder: "Translated message will appear here".localized(),
			onLocaleChange: { locale in
				viewModel.updateTranslatedLocale(locale)
			},
			onSwap: {
				viewModel.swapLanguages()
			},
			isFullScreen: false,
			onToggleFullScreen: { },
			deviceOrientation: viewModel.deviceOrientation
		)
	}

	private var nativeInputCard: some View {
		TranslationInputView(
			text: $viewModel.nativeText,
			isFocused: $isInputFocused,
			locale: viewModel.nativeLocale,
			targetLocale: viewModel.translatedLocale,
			availableLocales: TranslationLocale.allCases,
			placeholder: "".appendingFormat("Please input your message to be translated as %@".localized(), viewModel.translatedLocale.displayName.localized()),
			onLocaleChange: { locale in
				viewModel.updateNativeLocale(locale)
			},
			onSwap: {
				viewModel.swapLanguages()
			},
			onHistoryTapped: {
				showHistory = true
			},
			maxLength: 500
		)
	}

	@ViewBuilder
	private var bannerAd: some View {
		if !isInputFocused, !SwiftUIAdManager.isDisabled, !adManager.isAdFree {
			GeometryReader { proxy in
				BannerAdSwiftUIView(adWidth: proxy.size.width)
					.frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50)
			}
			.frame(height: 50)
			.padding(.horizontal, 16)
		}
	}

	private var actionButtons: some View {
		HStack(spacing: 12) {
			translateButton
			tableModeButton
		}
	}

	private var landscapeActionButtons: some View {
		HStack(spacing: 12) {
			translateButton

			Button(action: {
				presentSpeechRecognition()
			}) {
				Image(systemName: "mic.fill")
					.font(.system(size: 22, weight: .semibold))
					.frame(width: 56, height: 56)
					.background(Color.duoSurface)
					.foregroundStyle(Color.duoThemAccentDeep)
					.clipShape(.rect(cornerRadius: 16, style: .continuous))
			}
			.buttonStyle(.plain)
			.accessibilityLabel("Speak".localized())

			tableModeButton
		}
	}

	private var translateButton: some View {
		Button(action: {
			isInputFocused = false
			viewModel.translate()
		}) {
			HStack {
				if viewModel.isTranslating {
					ProgressView()
						.progressViewStyle(CircularProgressViewStyle(tint: .white))
						.scaleEffect(0.8)
				} else {
					Text("Translate")
						.font(.system(size: 17, weight: .semibold))
				}
			}
			.frame(maxWidth: .infinity)
			.frame(height: 52)
			.background(
				LinearGradient(
					colors: [
						.duoThemAccent,
						.duoThemAccentDeep
					],
					startPoint: .leading,
					endPoint: .trailing
				)
			)
			.foregroundStyle(.white)
			.clipShape(.rect(cornerRadius: 16, style: .continuous))
		}
		.disabled(!viewModel.canTranslate)
	}

	private var tableModeButton: some View {
		Button(action: {
			isInputFocused = false
			lastTableModeTranslationInput = viewModel.nativeText.trimmingCharacters(in: .whitespacesAndNewlines)
			isTableModePresented = true
		}) {
			Image(systemName: "person.line.dotted.person.fill")
				.font(.system(size: 18, weight: .semibold))
				.frame(width: 52, height: 52)
				.background(Color.duoThemAccent.opacity(0.14))
				.foregroundStyle(Color.duoThemAccentDeep)
				.clipShape(.rect(cornerRadius: 16, style: .continuous))
				.overlay(
					RoundedRectangle(cornerRadius: 16, style: .continuous)
						.stroke(Color.duoThemAccent.opacity(0.24), lineWidth: 1)
				)
		}
		.buttonStyle(.plain)
		.accessibilityLabel("Table Mode")
	}

	@ViewBuilder
	private var errorMessageView: some View {
		if let errorMessage = viewModel.errorMessage {
			Text(errorMessage)
				.font(.system(size: 14))
				.foregroundColor(.red)
				.frame(maxWidth: .infinity, alignment: .leading)
		}
	}

	private var adFreeToastView: some View {
		VStack {
			Spacer()
			HStack(spacing: 6) {
				Image(systemName: "checkmark.circle.fill")
					.foregroundStyle(.green)
				Text("Ad-free for 1 hour")
					.font(.system(size: 14, weight: .medium))
			}
			.padding(.horizontal, 16)
			.padding(.vertical, 10)
			.background(.regularMaterial, in: Capsule())
			.padding(.bottom, usesCompactHeightLayout ? 32 : 100)
			.accessibilityElement(children: .combine)
		}
		.transition(.opacity.combined(with: .move(edge: .bottom)))
		.allowsHitTesting(false)
	}

	// MARK: - Private helpers

	private func presentAdFreeToast() {
		adFreeToastTask?.cancel()
		withAnimation(.easeInOut(duration: 0.3)) {
			showAdFreeToast = true
		}
		adFreeToastTask = Task { @MainActor in
			try? await Task.sleep(for: .seconds(2))
			guard !Task.isCancelled else { return }
			withAnimation(.easeInOut(duration: 0.3)) {
				showAdFreeToast = false
			}
		}
	}

	private func saveTranslationEntry() {
		let entry = TranslationEntry(
			sourceText: viewModel.nativeText,
			translatedText: viewModel.translatedText,
			sourceLang: viewModel.nativeLocale.rawValue,
			targetLang: viewModel.translatedLocale.rawValue
		)
		modelContext.insert(entry)
	}

	private func applyRetranslate(sourceText: String, translatedText: String, sourceLang: String, targetLang: String) {
		if let source = TranslationLocale(rawValue: sourceLang) {
			viewModel.updateNativeLocale(source)
		}
		if let target = TranslationLocale(rawValue: targetLang) {
			viewModel.updateTranslatedLocale(target)
		}
		viewModel.nativeText = sourceText
		viewModel.translatedText = translatedText
	}

	private func presentSpeechRecognition() {
		isInputFocused = false
		speechDraftText = ""
		showSpeechRecognition = true
	}

	private func processRecognizedSpeech() {
		isInputFocused = false
		viewModel.nativeText = speechDraftText
		showSpeechRecognition = false

		Task { @MainActor in
			await Task.yield()
			if isTableModePresented {
				translateTableModeInputIfNeeded()
			} else {
				viewModel.translate()
			}
		}
	}

	private func translateTableModeInputIfNeeded() {
		guard isTableModePresented else { return }
		guard !showSpeechRecognition else { return }

		let currentInput = viewModel.nativeText.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !currentInput.isEmpty else { return }
		guard currentInput != lastTableModeTranslationInput else { return }
		guard !viewModel.isTranslating else { return }

		lastTableModeTranslationInput = currentInput
		viewModel.translate()
	}
}

// MARK: - DuoTableModeView

private struct DuoTableModeView: View {
	@Environment(\.verticalSizeClass) private var verticalSizeClass

	let sourceText: String
	let translatedText: String
	let sourceLocale: TranslationLocale
	let targetLocale: TranslationLocale
	let onExit: () -> Void
	let onSpeakToReply: () -> Void
	let onSwap: () -> Void

	var body: some View {
		GeometryReader { proxy in
			if verticalSizeClass == .compact {
				landscapeOutputOnlyContent(proxy: proxy)
			} else {
				portraitTableModeContent(proxy: proxy)
			}
		}
		.ignoresSafeArea()
		.background(Color.duoBackground)
		.statusBarHidden(true)
		.accessibilityElement(children: .contain)
	}

	@ViewBuilder
	private func portraitTableModeContent(proxy: GeometryProxy) -> some View {
		VStack(spacing: 0) {
			DuoTableModePanel(
				roleTitle: "THEM".localized(),
				locale: targetLocale,
				text: translatedText,
				placeholder: "Translated message will appear here".localized(),
				accent: .duoThemAccentDeep,
				textColor: .duoTableThemText,
				backgroundColors: [.duoTableThemBackground, .duoTableThemBackgroundDeep],
				isUpsideDown: true
			)
			.frame(height: proxy.size.height / 2)

			DuoTableModePanel(
				roleTitle: "YOU".localized(),
				locale: sourceLocale,
				text: sourceText,
				placeholder: "Please input your message".localized(),
				accent: .duoYouAccentDeep,
				textColor: .duoTableYouText,
				backgroundColors: [.duoTableYouBackground, .duoTableYouBackgroundDeep],
				isUpsideDown: false,
				onExit: onExit,
				onSpeakToReply: onSpeakToReply
			)
			.frame(height: proxy.size.height / 2)
		}
		.overlay(alignment: .center) {
			Button(action: onSwap) {
				HStack(spacing: -3) {
					Text("↑")
					Text("↓")
				}
					.font(.system(size: 22, weight: .medium, design: .rounded))
					.foregroundStyle(Color.duoTextMuted)
					.frame(width: 64, height: 64)
			}
			.buttonStyle(.plain)
			.ifLiquidGlassControl(fallbackShape: .circle)
			.contentShape(Circle())
			.accessibilityLabel("Swap languages".localized())
		}
	}

	@ViewBuilder
	private func landscapeOutputOnlyContent(proxy: GeometryProxy) -> some View {
		let displayText = translatedText.isEmpty ? "Translated message will appear here".localized() : translatedText
		let hasLongText = displayText.count > 80
		let horizontalPadding = max(64, min(proxy.size.width * 0.12, 150))
		let fontSize = hasLongText ? max(32, min(proxy.size.height * 0.16, 58)) : max(42, min(proxy.size.height * 0.21, 78))

		ZStack {
			LinearGradient(
				colors: [.duoTableThemBackground, .duoTableThemBackgroundDeep],
				startPoint: .topLeading,
				endPoint: .bottomTrailing
			)

			VStack(spacing: 0) {
				HStack(alignment: .top) {
					HStack(spacing: 10) {
						Circle()
							.fill(Color.duoThemAccent)
							.frame(width: 8, height: 8)

						Text("TABLE MODE · OUTPUT ONLY")
							.font(.system(size: 14, weight: .bold, design: .rounded))
							.tracking(4)
							.foregroundStyle(Color.duoThemAccentDeep)
					}
					.padding(.horizontal, 18)
					.frame(height: 42)
					.background(Color.duoSurface, in: Capsule())
					.shadow(color: Color.duoThemAccent.opacity(0.16), radius: 18, x: 0, y: 8)

					Spacer()

					Button(action: onExit) {
						Image(systemName: "xmark")
							.font(.system(size: 22, weight: .medium, design: .rounded))
							.foregroundStyle(Color.duoThemAccentDeep)
							.frame(width: 54, height: 54)
							.background(Color.duoSurface, in: Circle())
							.shadow(color: Color.duoThemAccent.opacity(0.16), radius: 18, x: 0, y: 8)
					}
					.buttonStyle(.plain)
					.contentShape(Circle())
					.accessibilityLabel("Exit Table Mode".localized())
				}
				.padding(.top, 22)
				.padding(.horizontal, 52)

				Spacer(minLength: 20)

				ScrollView(.vertical) {
					Text(displayText)
						.font(.system(size: fontSize, weight: .bold, design: .rounded))
						.foregroundStyle(Color.duoTableThemText)
						.multilineTextAlignment(.center)
						.lineSpacing(6)
						.minimumScaleFactor(0.55)
						.fixedSize(horizontal: false, vertical: true)
						.padding(.horizontal, horizontalPadding)
						.frame(maxWidth: .infinity)
				}
				.frame(maxHeight: proxy.size.height * 0.48)
				.scrollBounceBehavior(.basedOnSize)
				.accessibilityLabel(displayText)

				Spacer(minLength: 42)
			}
		}
	}
}

private struct DuoTableModePanel: View {
	let roleTitle: String
	let locale: TranslationLocale
	let text: String
	let placeholder: String
	let accent: Color
	let textColor: Color
	let backgroundColors: [Color]
	let isUpsideDown: Bool
	var onExit: (() -> Void)?
	var onSpeakToReply: (() -> Void)?

	private var displayText: String {
		text.isEmpty ? placeholder : text
	}

	var body: some View {
		ZStack(alignment: .topTrailing) {
			LinearGradient(
				colors: backgroundColors,
				startPoint: .topLeading,
				endPoint: .bottomTrailing
			)

			GeometryReader { proxy in
				let hasLongText = displayText.count > 80
				let isInputPanel = onSpeakToReply != nil
				let usesCenterFadeLayout = supportsLiquidGlass && (isInputPanel || isUpsideDown)
				let textHeightRatio = onSpeakToReply == nil ? 0.48 : 0.44
				let textMaxHeight = max(150, proxy.size.height * textHeightRatio)
				let textFontSize: CGFloat = hasLongText ? (isUpsideDown ? 34 : 28) : (isUpsideDown ? 42 : 34)
				let topSpacerHeight: CGFloat = usesCenterFadeLayout ? 42 : (hasLongText ? 24 : 42)
				let bottomSpacerHeight: CGFloat = usesCenterFadeLayout ? 0 : (hasLongText ? 28 : (isUpsideDown ? 82 : 62))
				let bottomFadeLength: CGFloat = usesCenterFadeLayout && isInputPanel ? 60 : 44

				ZStack(alignment: .bottom) {
					if usesCenterFadeLayout {
						ScrollView(.vertical) {
							Text(displayText)
								.font(.system(size: textFontSize, weight: .bold, design: .rounded))
								.foregroundStyle(textColor)
								.multilineTextAlignment(.center)
								.lineSpacing(4)
								.minimumScaleFactor(0.45)
								.fixedSize(horizontal: false, vertical: true)
								.padding(.horizontal, 30)
								.frame(maxWidth: .infinity)
						}
						.frame(maxHeight: .infinity)
						.contentMargins(.top, 112, for: .scrollContent)
						.contentMargins(.bottom, isInputPanel ? 96 : 44, for: .scrollContent)
						.scrollEdgeFade(isEnabled: true, topLength: 116, bottomLength: bottomFadeLength)
						.scrollBounceBehavior(.basedOnSize)
						.accessibilityLabel(displayText)

						VStack {
							DuoTableModeLanguagePill(
								roleTitle: roleTitle,
								locale: locale,
								accent: accent
							)
							.padding(.top, topSpacerHeight)

							Spacer()
						}

						if let onSpeakToReply {
							speakToReplyButton(action: onSpeakToReply)
								.padding(.bottom, 34)
								.accessibilityLabel("Speak to reply".localized())
						}
					} else {
						VStack(spacing: 22) {
							Spacer(minLength: topSpacerHeight)

							DuoTableModeLanguagePill(
								roleTitle: roleTitle,
								locale: locale,
								accent: accent
							)

							ScrollView(.vertical) {
								Text(displayText)
									.font(.system(size: textFontSize, weight: .bold, design: .rounded))
									.foregroundStyle(textColor)
									.multilineTextAlignment(.center)
									.lineSpacing(4)
									.minimumScaleFactor(0.45)
									.fixedSize(horizontal: false, vertical: true)
									.padding(.horizontal, 30)
									.frame(maxWidth: .infinity)
							}
							.frame(maxHeight: textMaxHeight)
							.contentMargins(.bottom, isInputPanel ? 72 : 0, for: .scrollContent)
							.scrollEdgeFade(isEnabled: isInputPanel, topLength: 0, bottomLength: bottomFadeLength)
							.scrollBounceBehavior(.basedOnSize)
							.accessibilityLabel(displayText)

							if let onSpeakToReply {
								speakToReplyButton(action: onSpeakToReply)
									.padding(.vertical, 12)
									.padding(.horizontal, 10)
									.contentShape(Rectangle())
									.accessibilityLabel("Speak to reply".localized())
							}

							Spacer(minLength: bottomSpacerHeight)
						}
					}
				}
				.frame(maxWidth: .infinity, maxHeight: .infinity)
			}

			if let onExit {
				Button(action: onExit) {
					Image(systemName: "xmark")
						.font(.system(size: 15, weight: .bold, design: .rounded))
						.foregroundStyle(textColor)
						.frame(width: 44, height: 44)
				}
				.buttonStyle(.plain)
				.ifLiquidGlassControl(fallbackShape: .circle)
				.contentShape(Circle())
				.accessibilityLabel("Exit Table Mode".localized())
				.padding(.top, 18)
				.padding(.trailing, 18)
			}
		}
		.rotationEffect(.degrees(isUpsideDown ? 180 : 0))
	}

	private var supportsLiquidGlass: Bool {
		if #available(iOS 26, *) {
			return true
		}

		return false
	}

	@ViewBuilder
	private func speakToReplyButton(action: @escaping () -> Void) -> some View {
		Button(action: action) {
			Text("🎤 \("Speak to reply".localized())")
				.font(.system(size: 18, weight: .bold, design: .rounded))
				.foregroundStyle(accent)
				.padding(.horizontal, 20)
				.frame(minHeight: 42)
		}
		.buttonStyle(.plain)
		.ifLiquidGlassButton(accent: accent)
	}
}

private extension View {
	@ViewBuilder
	func ifLiquidGlassButton(accent: Color) -> some View {
		if #available(iOS 26, *) {
			self
				.glassEffect(.regular.interactive(), in: .capsule)
		} else {
			self
				.background(Color.duoSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
				.shadow(color: .black.opacity(0.07), radius: 12, x: 0, y: 6)
		}
	}

	@ViewBuilder
	func ifLiquidGlassControl(fallbackShape: ButtonFallbackShape) -> some View {
		if #available(iOS 26, *) {
			switch fallbackShape {
			case .circle:
				self
					.glassEffect(.regular.interactive(), in: .circle)
			case .capsule:
				self
					.glassEffect(.regular, in: .capsule)
			}
		} else {
			switch fallbackShape {
			case .circle:
				self
					.background(Color.duoSurface, in: Circle())
					.shadow(color: .black.opacity(0.12), radius: 18, x: 0, y: 8)
			case .capsule:
				self
					.background(Color.duoSurface, in: Capsule())
					.shadow(color: .black.opacity(0.08), radius: 14, x: 0, y: 8)
			}
		}
	}

	@ViewBuilder
	func scrollEdgeFade(isEnabled: Bool, topLength: CGFloat, bottomLength: CGFloat) -> some View {
		if isEnabled {
			mask {
				GeometryReader { proxy in
					let height = max(proxy.size.height, 1)
					let topFadeEnd = min(max(topLength / height, 0), 0.35)
					let bottomFadeStart = max(min(1 - (bottomLength / height), 1), 0.65)

					LinearGradient(
						stops: [
							.init(color: topLength > 0 ? .clear : .black, location: 0),
							.init(color: .black, location: topFadeEnd),
							.init(color: .black, location: bottomFadeStart),
							.init(color: .clear, location: 1)
						],
						startPoint: .top,
						endPoint: .bottom
					)
				}
			}
		} else {
			self
		}
	}
}

private enum ButtonFallbackShape {
	case circle
	case capsule
}

private struct DuoTableModeLanguagePill: View {
	let roleTitle: String
	let locale: TranslationLocale
	let accent: Color

	var body: some View {
		HStack(spacing: 8) {
			Text(locale.flagEmoji)
				.font(.system(size: 18))

			Text("\(roleTitle) · \(locale.displayName.uppercased())")
				.font(.system(size: 19, weight: .bold, design: .rounded))
				.foregroundStyle(accent)
				.tracking(1.6)
		}
		.padding(.horizontal, 24)
		.frame(minHeight: 54)
		.ifLiquidGlassControl(fallbackShape: .capsule)
		.accessibilityElement(children: .combine)
	}
}

// MARK: - DuoHeaderView

private struct DuoHeaderView: View {
	let onHistoryTapped: () -> Void
	let onAdFreeActivated: () -> Void

	var body: some View {
		HStack(spacing: 12) {
			HStack(spacing: 0) {
				Text("Talk")
					.foregroundStyle(Color.duoTextPrimary)
				Text("Trans")
					.foregroundStyle(Color.duoThemAccent)
			}

			Spacer()

			HStack(spacing: 8) {
				Button(action: onHistoryTapped) {
					Image(systemName: "clock.arrow.circlepath")
						.font(.system(size: 14, weight: .semibold))
						.foregroundStyle(Color.duoThemAccent)
						.frame(width: 32, height: 32)
						.background(Color.duoSurface, in: Circle())
				}
				.accessibilityLabel("Translation history")

				WatchAdButton(
					onAdFreeActivated: onAdFreeActivated,
					size: 32,
					cornerRadius: 16,
					iconSize: 14,
					backgroundColor: .duoSurface,
					backgroundOpacity: 1,
					borderOpacity: 0
				)
			}
		}
		.font(.system(size: 19, weight: .bold))
	}
}

// MARK: - DuoModeSelectorView

private struct DuoModeSelectorView: View {
	let isSpeechSelected: Bool
	let onTypeTapped: () -> Void
	let onSpeakTapped: () -> Void

	var body: some View {
		HStack(spacing: 0) {
			modeItem(title: "Type", systemImage: "keyboard", isSelected: !isSpeechSelected, action: onTypeTapped)
			modeItem(title: "Speak", systemImage: "mic", isSelected: isSpeechSelected, action: onSpeakTapped)
		}
		.padding(3)
		.background(Color.duoControlSurface.opacity(0.7), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
		.accessibilityLabel("Input mode")
	}

	private func modeItem(title: String, systemImage: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
		Button(action: action) {
			HStack(spacing: 6) {
				Image(systemName: systemImage)
				Text(title.localized())
			}
			.font(.system(size: 13, weight: .semibold))
			.foregroundStyle(isSelected ? Color.duoTextPrimary : Color.duoTextMuted)
			.frame(maxWidth: .infinity)
			.padding(.vertical, 8)
			.background(
				Group {
					if isSelected {
						RoundedRectangle(cornerRadius: 9, style: .continuous)
							.fill(Color.duoSurface)
					}
				}
			)
		}
		.buttonStyle(.plain)
		.accessibilityAddTraits(isSelected ? [.isSelected] : [])
	}
}

#Preview {
	TranslationScreen()
}
