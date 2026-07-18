# Codex 宠物周额度血条

把 Codex 的周额度和今日 Token 使用量显示在你当前使用的宠物头顶。

## 安装

安装前请确认：

- 使用 macOS 13 或更高版本。
- 已登录 Codex 桌面端。
- 已在 Codex 中开启并选择一只宠物。

### 从 GitHub 安装

打开终端，依次运行：

```sh
git clone --depth 1 https://github.com/Karidalmj/codex-pet-energy-bars.git
cd codex-pet-energy-bars
./scripts/install.sh
```

安装过程中会分别选择周额度和今日 Token 的颜色。默认颜色是：

- 周额度：紫色
- 今日 Token：橙色

### 作为 Codex 插件安装

```sh
codex plugin marketplace add Karidalmj/codex-pet-energy-bars
codex plugin add codex-pet-energy-bars@codex-pet-energy-bars
```

安装完成后，血条会自动出现在当前宠物的耳朵上方，不需要填写 API Key。

首次安装或升级后，请完全退出并重新打开一次 Codex，让无阴影的宠物显示方式生效。

## 最终效果

```text
W   [█████████░] 97%        Today
                              8.72M

             你的宠物
```

- 左侧只有一根周额度血条，显示剩余百分比。
- 右侧显示从本地当天零点到现在记录的 Token 使用量，单位为 M。
- 两项数据每分钟同步刷新；Codex 登录会话更新后会自动重新连接。
- 两项内容始终固定在宠物耳朵上方，不会遮住宠物身体。
- 拖动宠物时，显示内容会以 60 FPS 跟随移动。
- 窗口透明、没有阴影，也不会挡住鼠标操作。
- 用户可以在安装时自定义两项内容的颜色。
- 项目不包含任何宠物图片，只会把显示能力安装到用户自己的宠物上。
- 如果用户已经安装了支持状态变化的本地宠物包，宠物会随周额度在活泼、微困、欲睡三种状态之间变化。
