// utils/NovelExporter.ets
// 对局文本导出工具：把一句对话文本列表落盘到文件（如 novel.txt）。
// 目的：把 GameMain 页面内联的 fs 写文件副作用抽离，页面只做编排。
import fs from '@ohos.file.fs';

export class NovelExporter {
  /**
   * 追加/覆盖写入对局文本（一行一段）。
   * 目录不存在时自动创建。
   */
  static async writeTxt(context: Context, filePath: string, stringList: string[]): Promise<void> {
    try {
      if (!fs.accessSync(context.filesDir)) {
        fs.mkdirSync(context.filesDir, true)
        console.info('[NovelExporter] 创建目录:', context.filesDir)
      }

      const content = stringList.join('\n') + '\n';
      const file = fs.openSync(filePath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        const written = fs.writeSync(file.fd, content);
        console.info('[NovelExporter] 写入成功');
        console.info('[NovelExporter] 路径:', filePath);
        console.info('[NovelExporter] 写入字节数:', written);
      } finally {
        fs.closeSync(file);
      }
    } catch (error) {
      console.error('[NovelExporter] 写入失败:', JSON.stringify(error));
    }
  }
}
