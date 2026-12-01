#if DEBUG
import LoudibleCore
import SwiftUI

extension ViewPreviews {
    static var bookTile: [ViewPreview] {
        [
            bookTilePreview("tileUnselected", "Tile – unselected", width: 200, height: 280) {
                BookTile(book: PreviewData.books[0])
                    .frame(width: 150)
                    .padding()
            },
            bookTilePreview("tileSelected", "Tile – selected", width: 200, height: 280) {
                BookTile(book: PreviewData.books[0], state: BookTileState(isSelected: true))
                    .frame(width: 150)
                    .padding()
            },
            bookTilePreview("tileNoCover", "Tile – no cover", width: 200, height: 280) {
                BookTile(book: PreviewData.books[2])
                    .frame(width: 150)
                    .padding()
            },
            bookTilePreview(
                "tileLongTitle", "Tile – long title, several authors", width: 200, height: 280
            ) {
                BookTile(book: PreviewData.books[4])
                    .frame(width: 150)
                    .padding()
            },
            bookTilePreview("tileNoRuntime", "Tile – no runtime", width: 200, height: 280) {
                BookTile(book: PreviewData.books[7])
                    .frame(width: 150)
                    .padding()
            },
            bookTilePreview("tileDisabled", "Tile – disabled", width: 200, height: 280) {
                BookTile(book: PreviewData.books[0], canSelect: false)
                    .frame(width: 150)
                    .padding()
            },
            bookTilePreview("tileNotInLibrary", "Tile – not in library", width: 200, height: 280) {
                BookTile(
                    book: PreviewData.books[1],
                    state: PreviewData.tileState(isInLibrary: false, status: .downloaded)
                )
                .frame(width: 150)
                .padding()
            },
            bookTilePreview(
                "tileOtherMarketplace", "Tile – other marketplace", width: 200, height: 280
            ) {
                BookTile(
                    book: PreviewData.books[3],
                    state: BookTileState(marketplaceBadge: "UK", status: .downloaded)
                )
                .frame(width: 150)
                .padding()
            },
            bookTilePreview("tileQueued", "Tile – queued", width: 200, height: 280) {
                BookTile(
                    book: PreviewData.books[1],
                    state: PreviewData.tileState(status: .queued(.download))
                )
                .frame(width: 150)
                .padding()
            },
            bookTilePreview("tileDownloading", "Tile – downloading", width: 200, height: 280) {
                BookTile(
                    book: PreviewData.books[1],
                    state: PreviewData.tileState(
                        status: .running(
                            .download,
                            progress: 0.4,
                            transferred: TransferProgress(
                                bytesReceived: 132_000_000, bytesExpected: 288_000_000)))
                )
                .frame(width: 150)
                .padding()
            },
            bookTilePreview("tileExporting", "Tile – exporting", width: 200, height: 280) {
                BookTile(
                    book: PreviewData.books[1],
                    state: PreviewData.tileState(status: .running(.export, progress: 0.7))
                )
                .frame(width: 150)
                .padding()
            },
            bookTilePreview("tileFailed", "Tile – failed", width: 200, height: 280) {
                BookTile(
                    book: PreviewData.books[1],
                    state: PreviewData.tileState(
                        status: .failed(.download, "HTTP 403: Forbidden"))
                )
                .frame(width: 150)
                .padding()
            },
            bookTilePreview(
                "tileFailedPartial", "Tile – failed, part downloaded", width: 200, height: 280
            ) {
                BookTile(
                    book: PreviewData.books[1],
                    state: PreviewData.tileState(
                        status: .failed(
                            .download,
                            "The network connection was lost.",
                            kept: PreviewData.kept))
                )
                .frame(width: 150)
                .padding()
            },
            bookTilePreview("tilePaused", "Tile – download paused", width: 200, height: 280) {
                BookTile(
                    book: PreviewData.books[1],
                    state: PreviewData.tileState(status: .paused(PreviewData.kept))
                )
                .frame(width: 150)
                .padding()
            },
            bookTilePreview("tileDownloaded", "Tile – downloaded", width: 200, height: 280) {
                BookTile(
                    book: PreviewData.books[1],
                    state: PreviewData.tileState(status: .downloaded)
                )
                .frame(width: 150)
                .padding()
            },
            bookTilePreview("tileExported", "Tile – exported", width: 200, height: 280) {
                BookTile(
                    book: PreviewData.books[1], state: PreviewData.tileState(status: .exported)
                )
                .frame(width: 150)
                .padding()
            },
        ]
    }

    private static func bookTilePreview(
        _ id: String, _ title: String, width: CGFloat, height: CGFloat,
        @ViewBuilder content: @escaping () -> some View
    ) -> ViewPreview {
        ViewPreview(
            id, title, width: width, height: height,
            source: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .appendingPathComponent("BookTile.swift").path,
            content: content
        )
    }
}
#endif
