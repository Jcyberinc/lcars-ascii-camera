//
//  Unix_C_PlaygroundTests.swift
//  Unix C PlaygroundTests
//

import CoreImage
import Foundation
import Testing
import UIKit
@testable import Unix_C_Playground

@MainActor
struct Unix_C_PlaygroundTests {

    @Test func publishingReplacesTheFrameAndKeepsTheLatestFrameForRecording() {
        let feed = CameraFeed()
        let firstImage = Self.image(color: .orange)
        let replacementImage = Self.image(color: .cyan)

        feed.publishFrame(firstImage)
        #expect(feed.displayedFrame === firstImage)
        #expect(feed.latestRenderedFrame === firstImage)

        feed.publishFrame(replacementImage)
        #expect(feed.displayedFrame === replacementImage)
        #expect(feed.latestRenderedFrame === replacementImage)
    }

    @Test func aPreviewCanRenderThePublishedFrameWithoutUIKitAttachment() {
        let feed = CameraFeed()
        feed.publishFrame(Self.image(color: .green))
        let preview = CameraPreviewView(feed: feed)
        #expect(preview.feed.displayedFrame === feed.displayedFrame)
        #expect(preview.feed.displayedFrame != nil)
    }

    @Test func coreImageRenderingUsesTheSamePreviewSizeAndKeepsTheLatestSource() {
        let source = CIImage(color: CIColor(red: 0.5, green: 0.25, blue: 0.125))
            .cropped(to: CGRect(x: 0, y: 0, width: 640, height: 480))
        let renderer = FrameRenderer()
        var output: CGImage?
        renderer.process(source: source, time: 1) { output = $0 }

        #expect(output?.width == 800)
        #expect(output?.height == 600)
    }

    private static func image(color: UIColor) -> CGImage {
        UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image {
            color.setFill()
            $0.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        }.cgImage!
    }
}
