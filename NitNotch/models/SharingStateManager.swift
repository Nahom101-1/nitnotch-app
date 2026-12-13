//
//  SharingStateManager.swift
//  NitNotch
//
//  Created by Alexander on 2025-10-10.
//

import AppKit
import Combine
import Foundation

extension Notification.Name {
	static let sharingDidFinish = Notification.Name("com.nahom101.nitnotch.sharingDidFinish")
}

@MainActor
final class SharingStateManager: ObservableObject {
	static let shared = SharingStateManager()

	private var activeSessions: Int = 0 {
		didSet {
			let newValue = activeSessions > 0
			if newValue != preventNotchClose {
				preventNotchClose = newValue
				if !newValue {
					NotificationCenter.default.post(name: .sharingDidFinish, object: nil)
				}
			}
		}
	}

	@Published var preventNotchClose: Bool = false
	/// Number of items in an AirDrop send that is still in flight (drives the AirDrop glyph).
	@Published private(set) var airDropItemCount: Int = 0
	private var airDropSafetyTask: Task<Void, Never>?

	var isAirDropping: Bool { airDropItemCount > 0 }

	func beginAirDrop(itemCount: Int) {
		airDropItemCount = max(itemCount, 1)
		// didShare/didFail can go missing if the panel is dismissed oddly; never glow forever
		airDropSafetyTask?.cancel()
		airDropSafetyTask = Task { [weak self] in
			try? await Task.sleep(for: .seconds(90))
			if !Task.isCancelled { self?.airDropItemCount = 0 }
		}
	}

	func endAirDrop() {
		airDropSafetyTask?.cancel()
		airDropItemCount = 0
	}

	private var activeDelegates: [UUID: SharingLifecycleDelegate] = [:]

	private init() {}
	
	func requestCloseIfReady() {
		if !preventNotchClose {
			NotificationCenter.default.post(name: .sharingDidFinish, object: nil)
		}
	}

	func beginInteraction() {
		activeSessions += 1
	}

	func endInteraction() {
		if activeSessions > 0 { activeSessions -= 1 }
	}

	func makeDelegate(onEnd: (() -> Void)? = nil) -> SharingLifecycleDelegate {
		let id = UUID()
		let delegate = SharingLifecycleDelegate(id: id, onEnd: { [weak self] in
			onEnd?()
			self?.unregisterDelegate(id: id)
		}, onBegin: { [weak self] in
			self?.beginInteraction()
		}, onFinish: { [weak self] in
			self?.endInteraction()
		})
		activeDelegates[id] = delegate
		return delegate
	}

	private func unregisterDelegate(id: UUID) {
		activeDelegates.removeValue(forKey: id)
	}
}

final class SharingLifecycleDelegate: NSObject, NSSharingServiceDelegate, NSSharingServicePickerDelegate {
	let id: UUID
	private let onEnd: () -> Void
	private let onBegin: () -> Void
	private let onFinish: () -> Void

	private var pickerActive = false
	private var serviceInProgress = false
	private var finished = false
	private var timeoutTask: Task<Void, Never>?

	init(id: UUID, onEnd: @escaping () -> Void, onBegin: @escaping () -> Void, onFinish: @escaping () -> Void) {
		self.id = id
		self.onEnd = onEnd
		self.onBegin = onBegin
		self.onFinish = onFinish
	}
	
	deinit {
		timeoutTask?.cancel()
	}

	func markPickerBegan() {
		guard !pickerActive else { return }
		pickerActive = true
		onBegin()
	}

	func markServiceBegan() {
		guard !serviceInProgress else { return }
		serviceInProgress = true
		onBegin()
		startTimeoutFallback()
	}
	
	private func startTimeoutFallback() {
		timeoutTask?.cancel()
		timeoutTask = Task { @MainActor [weak self] in
			try? await Task.sleep(for: .seconds(2))
			guard let self = self, !Task.isCancelled else { return }
			if !self.finished {
				self.finishIfNeeded()
			}
		}
	}

	private func finishIfNeeded() {
		guard !finished else { return }
		finished = true
		timeoutTask?.cancel()
		onFinish()
		onEnd()
	}

	// MARK: - NSSharingServicePickerDelegate

	func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker, didChoose service: NSSharingService?) {
		if service == nil {
			if pickerActive && !serviceInProgress {
				finishIfNeeded()
			}
			return
		}

		service?.delegate = self
		serviceInProgress = true
		startTimeoutFallback()
	}

	// MARK: - NSSharingServiceDelegate

	func sharingService(_ sharingService: NSSharingService, willShareItems items: [Any]) {
		if !pickerActive && !serviceInProgress {
			onBegin()
		}
		serviceInProgress = true
		if Self.isAirDrop(sharingService) {
			let count = items.count
			MainActor.assumeIsolated { SharingStateManager.shared.beginAirDrop(itemCount: count) }
		}
	}

	func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
		endAirDropIfNeeded(sharingService)
		finishIfNeeded()
	}

	func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: Error) {
		endAirDropIfNeeded(sharingService)
		finishIfNeeded()
		// Closing the share sheet reports a "failure" too; only a real one is worth saying
		let cancelled = (error as NSError).domain == NSCocoaErrorDomain && (error as NSError).code == NSUserCancelledError
		guard !cancelled else { return }
		let service = sharingService.title
		MainActor.assumeIsolated {
			PingCenter.shared.post(title: "Couldn't share", detail: service, status: .fail)
		}
	}

	private func endAirDropIfNeeded(_ service: NSSharingService) {
		guard Self.isAirDrop(service) else { return }
		MainActor.assumeIsolated { SharingStateManager.shared.endAirDrop() }
	}

	private static let airDropTitle = NSSharingService(named: .sendViaAirDrop)?.title

	private static func isAirDrop(_ service: NSSharingService) -> Bool {
		airDropTitle != nil && service.title == airDropTitle
	}
}

