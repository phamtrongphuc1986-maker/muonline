#nullable enable
using System;
using Client.Main.Controls.UI.Common;
using Client.Main.Controls.UI.Game.Common;
using Client.Main.Core.Client;
using Client.Main.Core.Utilities;
using Client.Main.Controllers;
using Client.Main.Helpers;
using Client.Main.Models;
using Microsoft.Xna.Framework;
using Microsoft.Xna.Framework.Graphics;
using Microsoft.Xna.Framework.Input;

namespace Client.Main.Controls.UI.Game
{
    /// <summary>
    /// Small always-visible minimap in the top-right corner.
    /// Shows the area around the player and the X/Y coordinates.
    /// Tapping it (or the square button in its top-left corner) opens / closes the full map.
    /// </summary>
    public sealed class CornerMiniMapControl : UIControl
    {
        private const int FrameSize = 150;
        private const int MarginRight = 8;
        private const int MarginTop = 40;
        private const int ButtonSize = 24;

        private readonly MiniMapControl _fullMap;
        private readonly CharacterState _characterState;
        private bool _pressedInside;

        public CornerMiniMapControl(MiniMapControl fullMap, CharacterState characterState)
        {
            _fullMap = fullMap ?? throw new ArgumentNullException(nameof(fullMap));
            _characterState = characterState;

            AutoViewSize = false;
            Interactive = true;
            BackgroundColor = Color.Transparent;
            BorderColor = Color.Transparent;
            BorderThickness = 0;
            ControlSize = new Point(FrameSize, FrameSize);
            ViewSize = ControlSize;
            Reposition();
        }

        private void Reposition()
        {
            X = UiScaler.VirtualSize.X - FrameSize - MarginRight;
            Y = MarginTop;
        }

        public override void Update(GameTime gameTime)
        {
            base.Update(gameTime);
            Reposition();

            if (!Visible || Scene == null)
            {
                return;
            }

            _fullMap.UpdateCornerSurface(gameTime);

            var mouse = MuGame.Instance.UiMouseState;
            var prev = MuGame.Instance.PrevUiMouseState;
            bool down = mouse.LeftButton == ButtonState.Pressed;
            bool prevDown = prev.LeftButton == ButtonState.Pressed;
            Rectangle rect = DisplayRectangle;

            if (down && !prevDown && rect.Contains(mouse.Position))
            {
                _pressedInside = true;
            }

            if (_pressedInside)
            {
                // Do not let the tap reach the world (it would make the hero walk).
                Scene.SetMouseInputConsumed();
                if (!down)
                {
                    _pressedInside = false;
                    if (rect.Contains(mouse.Position))
                    {
                        ToggleFullMap();
                    }
                }
            }
        }

        private void ToggleFullMap()
        {
            if (_fullMap.Visible)
            {
                _fullMap.Hide();
            }
            else
            {
                _fullMap.Show();
            }
        }

        public override void Draw(GameTime gameTime)
        {
            if (Status != GameControlStatus.Ready || !Visible)
            {
                return;
            }

            var spriteBatch = GraphicsManager.Instance.Sprite;
            var pixel = GraphicsManager.Instance.Pixel;
            var font = GraphicsManager.Instance.Font;
            if (spriteBatch == null || pixel == null)
            {
                return;
            }

            SpriteBatchScope? scope = null;
            if (!SpriteBatchScope.BatchIsBegun)
            {
                scope = new SpriteBatchScope(
                    spriteBatch,
                    SpriteSortMode.Deferred,
                    BlendState.AlphaBlend,
                    SamplerState.LinearClamp,
                    transform: UiScaler.SpriteTransform);
            }

            try
            {
                Rectangle rect = DisplayRectangle;

                // Frame
                spriteBatch.Draw(pixel, rect, ModernHudTheme.BorderOuter * 0.9f);
                var inner = new Rectangle(rect.X + 2, rect.Y + 2, rect.Width - 4, rect.Height - 4);
                spriteBatch.Draw(pixel, inner, new Color(8, 10, 14) * 0.85f);

                // Map around the player
                Texture2D? surface = _fullMap.CornerSurface;
                if (surface != null)
                {
                    spriteBatch.Draw(surface, inner, Color.White);
                }
                else if (font != null)
                {
                    DrawCentered(spriteBatch, font, "...", inner, 0.5f, ModernHudTheme.TextGray);
                }

                // Coordinates strip at the bottom of the frame
                if (font != null)
                {
                    string coords = $"X:{_characterState.PositionX}  Y:{_characterState.PositionY}";
                    const float coordsScale = 0.45f;
                    Vector2 size = font.MeasureString(coords) * coordsScale;
                    int stripHeight = (int)size.Y + 4;
                    var strip = new Rectangle(inner.X, inner.Bottom - stripHeight, inner.Width, stripHeight);
                    spriteBatch.Draw(pixel, strip, Color.Black * 0.6f);
                    var pos = new Vector2(strip.X + (strip.Width - size.X) / 2f, strip.Y + 2);
                    spriteBatch.DrawString(font, coords, pos + Vector2.One, Color.Black * 0.8f,
                        0f, Vector2.Zero, coordsScale, SpriteEffects.None, 0f);
                    spriteBatch.DrawString(font, coords, pos, Color.White,
                        0f, Vector2.Zero, coordsScale, SpriteEffects.None, 0f);
                }

                // Expand button (top-left corner of the frame)
                var button = new Rectangle(inner.X + 3, inner.Y + 3, ButtonSize, ButtonSize);
                spriteBatch.Draw(pixel, button, Color.Black * 0.55f);
                DrawOutline(spriteBatch, pixel, button, Color.White * 0.9f, 2);
                var icon = new Rectangle(button.X + 7, button.Y + 7, button.Width - 14, button.Height - 14);
                DrawOutline(spriteBatch, pixel, icon, Color.White * 0.9f, 1);

                // Border accent
                DrawOutline(spriteBatch, pixel, rect, ModernHudTheme.Accent * 0.6f, 1);
            }
            finally
            {
                scope?.Dispose();
            }
        }

        private static void DrawOutline(SpriteBatch sb, Texture2D pixel, Rectangle r, Color color, int t)
        {
            sb.Draw(pixel, new Rectangle(r.X, r.Y, r.Width, t), color);
            sb.Draw(pixel, new Rectangle(r.X, r.Bottom - t, r.Width, t), color);
            sb.Draw(pixel, new Rectangle(r.X, r.Y, t, r.Height), color);
            sb.Draw(pixel, new Rectangle(r.Right - t, r.Y, t, r.Height), color);
        }

        private static void DrawCentered(SpriteBatch sb, SpriteFont font, string text, Rectangle r, float scale, Color color)
        {
            Vector2 size = font.MeasureString(text) * scale;
            var pos = new Vector2(r.X + (r.Width - size.X) / 2f, r.Y + (r.Height - size.Y) / 2f);
            sb.DrawString(font, text, pos, color, 0f, Vector2.Zero, scale, SpriteEffects.None, 0f);
        }
    }
}
