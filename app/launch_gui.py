import logging
import os
import sys

from pdf2zh.doclayout import ModelInstance, OnnxModel


def main(port: int) -> None:
    logging.basicConfig(level=logging.INFO)
    no_proxy = os.environ.get("no_proxy") or os.environ.get("NO_PROXY")
    bypass = ",".join(filter(None, (no_proxy, "127.0.0.1", "localhost")))
    os.environ.update(NO_PROXY=bypass, no_proxy=bypass)
    ModelInstance.value = OnnxModel.load_available()

    from pdf2zh.gui import demo

    demo.title = "PDFMathTranslate · pdf2zh-macos"
    demo.launch(
        server_name="127.0.0.1",
        server_port=port,
        inbrowser=False,
        share=False,
    )


if __name__ == "__main__":
    main(int(sys.argv[1]))
