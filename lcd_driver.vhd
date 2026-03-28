library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_ARITH.ALL;
use IEEE.STD_LOGIC_UNSIGNED.ALL;

entity lcd_driver is
    Port ( 
        clk_1mhz : in  STD_LOGIC;
        reset    : in  STD_LOGIC;
        
        -- KULLANICI ARAYÜZÜ (Top Module burayý kullanacak)
        i_data   : in  STD_LOGIC_VECTOR(7 downto 0); -- Gönderilecek harf kodu
        i_rs     : in  STD_LOGIC;                    -- 0: Komut, 1: Harf
        i_start  : in  STD_LOGIC;                    -- "Yazmaya baþla" sinyali
        o_busy   : out STD_LOGIC;                    -- "Meþgulüm bekle" sinyali
        
        -- FÝZÝKSEL ÇIKIÞLAR (LCD'ye gidecek)
        lcd_rs   : out STD_LOGIC;
        lcd_en   : out STD_LOGIC;
        lcd_d    : out STD_LOGIC_VECTOR (3 downto 0)
    );
end lcd_driver;

architecture Behavioral of lcd_driver is
    
    type state_type is (power_up, init_seq, idle, send_high, send_low, wait_pulse, done_pulse);
    signal state : state_type := power_up;
    
    signal clk_count : integer := 0;
    
    -- Ýç sinyaller
    signal data_latched : std_logic_vector(7 downto 0);
    signal rs_latched   : std_logic;
    signal init_step    : integer range 0 to 10 := 0;

begin

    process(clk_1mhz, reset)
    begin
        if reset = '1' then
            state <= power_up;
            o_busy <= '1'; -- Reset anýnda meþgulüz
            lcd_en <= '0';
            init_step <= 0;
            clk_count <= 0;
            
        elsif rising_edge(clk_1mhz) then
            
            case state is
                -- 1. BAÞLANGIÇ BEKLEMESÝ (50ms)
                when power_up =>
                    o_busy <= '1'; -- Dýþarýya "Ben hazýr deðilim" de
                    if clk_count < 50000 then 
                        clk_count <= clk_count + 1;
                    else
                        clk_count <= 0;
                        state <= init_seq;
                        init_step <= 0;
                    end if;

                -- 2. OTOMATÝK INIT (LCD Ayarlarý)
                when init_seq =>
                    o_busy <= '1';
                    -- Standart Init Komutlarýný sýrayla data hattýna yükle
                    case init_step is
                        when 0 => data_latched <= X"33"; rs_latched <= '0';
                        when 1 => data_latched <= X"32"; rs_latched <= '0';
                        when 2 => data_latched <= X"28"; rs_latched <= '0'; -- 4-bit, 2 satýr
                        when 3 => data_latched <= X"0C"; rs_latched <= '0'; -- Display ON
                        when 4 => data_latched <= X"06"; rs_latched <= '0'; -- Increment cursor
                        when 5 => data_latched <= X"01"; rs_latched <= '0'; -- Clear Screen
                        when others => state <= idle; -- Init bitti, IDLE'a geç
                    end case;
                    
                    if init_step <= 5 then
                        state <= send_high; -- Bu komutu gönder
                    end if;

                -- 3. BOÞTA BEKLEME (IDLE) - Top Module'den emir bekler
                when idle =>
                    o_busy <= '0'; -- "Müsaitim, veri gönderebilirsin"
                    lcd_en <= '0';
                    init_step <= 6; -- Init bittiði için artýk bunu kullanmýyoruz ama güvenli bölge
                    
                    if i_start = '1' then
                        data_latched <= i_data; -- Gelen veriyi kap
                        rs_latched   <= i_rs;   -- RS bilgisini kap
                        o_busy <= '1';          -- "Meþgul moda geçtim"
                        state <= send_high;
                    end if;

                -- 4. ÜST 4 BIT GÖNDERME
                when send_high =>
                    lcd_rs <= rs_latched;
                    lcd_d  <= data_latched(7 downto 4);
                    lcd_en <= '1';
                    state  <= send_low; -- Arada 1 cycle pulse geniþliði
                    
                -- 5. ARA BEKLEME VE ALT 4 BIT HAZIRLIÐI
                when send_low =>
                    lcd_en <= '0';
                    if clk_count < 2 then -- Çok kýsa bekle
                        clk_count <= clk_count + 1;
                    else
                        clk_count <= 0;
                        lcd_d  <= data_latched(3 downto 0);
                        lcd_en <= '1';
                        state <= wait_pulse;
                    end if;
                    
                -- 6. PULSE BÝTÝR VE BEKLEME SÜRESÝ
                when wait_pulse =>
                    lcd_en <= '0';
                    -- Clear komutu (0x01) uzun sürer, diðerleri kýsa
                    if (data_latched = X"01") then
                         if clk_count < 2000 then -- 2ms
                            clk_count <= clk_count + 1;
                         else
                            state <= done_pulse;
                         end if;
                    else
                         if clk_count < 50 then -- 50us
                            clk_count <= clk_count + 1;
                         else
                            state <= done_pulse;
                         end if;
                    end if;

                -- 7. ÝÞLEM TAMAMLANDI KARARI
                when done_pulse =>
                    clk_count <= 0;
                    -- Eðer init aþamasýndaysak init'e geri dön
                    if init_step < 6 then
                        init_step <= init_step + 1;
                        state <= init_seq;
                    else
                        -- Eðer normal yazý yazýyorsak IDLE'a dön
                        state <= idle;
                    end if;
                    
            end case;
        end if;
    end process;
end Behavioral;