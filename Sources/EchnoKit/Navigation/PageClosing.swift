extension Array where Element: Equatable {

    /// Closes `page` if it is the one on top of this navigation path.
    ///
    /// For a page that closes itself when its work is done. Two quick taps run
    /// that work twice, and the second finds the page already gone. Taking the
    /// last element off an empty path would crash; this does nothing.
    public mutating func close(_ page: Element) {
        if last == page { removeLast() }
    }
}
