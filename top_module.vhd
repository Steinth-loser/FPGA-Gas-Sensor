library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity top_module is
    Port ( 
        clk      : in  STD_LOGIC;
        btnC     : in  STD_LOGIC; -- Reset Butonu
        
        -- LCD Çýkýþlarý (JA Portu)
        JA       : out STD_LOGIC_VECTOR(7 downto 0);
        
        -- On-board LED'ler (Seviye Göstergesi)
        led      : out STD_LOGIC_VECTOR(15 downto 0);
        
        -- XADC Giriþleri
        vauxp6   : in  STD_LOGIC; 
        vauxn6   : in  STD_LOGIC;
        
        -- HARÝCÝ ÇIKIÞLAR (JB Portu - XDC'ye eklediðimiz yerler)
        motor_pwm      : out STD_LOGIC; -- Motor Hýz Kontrolü
        buzzer         : out STD_LOGIC; -- Buzzer Sinyali
        ext_led_green  : out STD_LOGIC; -- Harici Yeþil LED
        ext_led_yellow : out STD_LOGIC; -- Harici Sarý LED
        ext_led_red    : out STD_LOGIC  -- Harici Kýrmýzý LED
    );
end top_module;

architecture Behavioral of top_module is

    -- BÝLEÞEN TANIMLAMALARI ---------------------------------------
    component clock_divider
        Port ( clk_in : in STD_LOGIC; clk_1mhz : out STD_LOGIC; clk_blink : out STD_LOGIC);
    end component;
    
    component lcd_driver
        Port ( 
            clk_1mhz : in STD_LOGIC; reset : in STD_LOGIC;
            i_data : in STD_LOGIC_VECTOR(7 downto 0);
            i_rs : in STD_LOGIC; i_start : in STD_LOGIC;
            o_busy : out STD_LOGIC;
            lcd_rs : out STD_LOGIC; lcd_en : out STD_LOGIC; lcd_d : out STD_LOGIC_VECTOR (3 downto 0)
        );
    end component;

    component pwm_generator
        Port (
            clk : in STD_LOGIC; reset : in STD_LOGIC;
            duty_cycle : in INTEGER range 0 to 100;
            pwm_out : out STD_LOGIC
        );
    end component;
    
    component xadc_wiz_0
        Port ( 
            daddr_in    : in  STD_LOGIC_VECTOR (6 downto 0);
            dclk_in     : in  STD_LOGIC;
            den_in      : in  STD_LOGIC;
            di_in       : in  STD_LOGIC_VECTOR (15 downto 0);
            dwe_in      : in  STD_LOGIC;
            reset_in    : in  STD_LOGIC;
            do_out      : out STD_LOGIC_VECTOR (15 downto 0);
            drdy_out    : out STD_LOGIC;
            eoc_out     : out STD_LOGIC;
            vp_in       : in  STD_LOGIC;
            vn_in       : in  STD_LOGIC;
            vauxp6      : in  STD_LOGIC;
            vauxn6      : in  STD_LOGIC
        );
    end component;

    -- SÝNYALLER ---------------------------------------------------
    
    -- Saat Sinyalleri
    signal w_clk_1mhz : std_logic;
    signal w_clk_blink: std_logic; -- 2 Hz civarý yanýp sönme sinyali
    
    -- LCD Sinyalleri
    signal w_busy     : std_logic;
    signal r_data     : std_logic_vector(7 downto 0);
    signal r_rs       : std_logic;
    signal r_start    : std_logic := '0';
    signal w_lcd_rs, w_lcd_en : std_logic;
    signal w_lcd_d    : std_logic_vector(3 downto 0);
    
    -- XADC Sinyalleri
    signal adc_data_raw : std_logic_vector(15 downto 0);
    signal eoc_sig      : std_logic;
    signal channel_addr : std_logic_vector(6 downto 0) := "0010110"; -- 0x16 (VAUX6)
    
    -- Ýþlenmiþ Veriler
    signal gas_level_raw : integer range 0 to 4095; -- 12-bit ham veri
    signal gas_value     : integer range 0 to 10;   -- 0-10 arasý ölçeklenmiþ
    
    -- PWM Kontrolü
    signal motor_speed   : integer range 0 to 100 := 0;
    
    -- LCD State Machine
    type main_state_type is (st_idle, st_clear, st_line1, st_line2, st_wait_refresh);
    signal state : main_state_type := st_idle;
    
    -- Ekran Metinleri için Yardýmcýlar
    type char_array is array (1 to 16) of character;
    signal line1_buffer : char_array := "Init...         ";
    signal line2_buffer : char_array := "Wait...         ";
    signal char_cnt : integer range 1 to 17 := 1;
    signal refresh_cnt : integer := 0; -- Ekraný çok sýk güncellememek için

    -- Yardýmcý Fonksiyon: Karakteri Hex'e çevir
    function char_to_hex(c : character) return std_logic_vector is
    begin
        return std_logic_vector(to_unsigned(character'pos(c), 8));
    end function;
    
    -- Yardýmcý Fonksiyon: Integer'ý (0-9) Char'a çevir
    function int_to_char(i : integer) return character is
    begin
        case i is
            when 0 => return '0'; when 1 => return '1'; when 2 => return '2';
            when 3 => return '3'; when 4 => return '4'; when 5 => return '5';
            when 6 => return '6'; when 7 => return '7'; when 8 => return '8';
            when 9 => return '9';
            when others => return 'X';
        end case;
    end function;

begin

    -- 1. BÝLEÞEN BAÐLANTILARI -------------------------------------
    U_CLK : clock_divider port map (
        clk_in => clk, clk_1mhz => w_clk_1mhz, clk_blink => w_clk_blink
    );

    U_LCD : lcd_driver port map (
        clk_1mhz => w_clk_1mhz, reset => btnC,
        i_data => r_data, i_rs => r_rs, i_start => r_start,
        o_busy => w_busy,
        lcd_rs => w_lcd_rs, lcd_en => w_lcd_en, lcd_d => w_lcd_d
    );
    
    U_PWM : pwm_generator port map (
        clk => clk, reset => btnC,
        duty_cycle => motor_speed,
        pwm_out => motor_pwm
    );

    U_ADC : xadc_wiz_0 port map (
        daddr_in => channel_addr, dclk_in => clk, den_in => eoc_sig,
        di_in => (others=>'0'), dwe_in => '0', reset_in => '0',
        do_out => adc_data_raw, eoc_out => eoc_sig,
        vp_in => '0', vn_in => '0', vauxp6 => vauxp6, vauxn6 => vauxn6
    );

    -- 2. VERÝ ÝÞLEME VE MANTIK ------------------------------------
    process(clk)
    begin
        if rising_edge(clk) then
            if eoc_sig = '1' then
                -- 12 bitlik veriyi al (MSB aligned olduðu için üst 12 biti alýyoruz)
                gas_level_raw <= to_integer(unsigned(adc_data_raw(15 downto 4)));
                
                -- 0-4095 arasýný 0-10 arasýna haritalama
                -- Basit matematik: (Value * 10) / 4095
                gas_value <= (to_integer(unsigned(adc_data_raw(15 downto 4))) * 10) / 4095; --buraya dikkat. biz max 0.45 okuyoruz. ona göre oranlanmalý?
            end if;
        end if;
    end process;

    -- 3. ÇIKIÞLARI KONTROL ET (Sensör Deðerine Göre) --------------
    process(gas_value, w_clk_blink)
    begin
        -- Varsayýlanlar
        ext_led_green <= '0'; ext_led_yellow <= '0'; ext_led_red <= '0';
        buzzer <= '0';
        motor_speed <= 0;
        led <= (others => '0'); -- On-board LED'leri temizle

        -- On-Board LED Bar Göstergesi (Görsel þov için)
        -- Eðer gaz 3 ise ilk 3 LED yansýn vb.
        for i in 0 to 15 loop
            if i < gas_value then led(i) <= '1'; else led(i) <= '0'; end if;
        end loop;

        -- PROJE SENARYOSU
        if gas_value <= 1 then
            -- STATE: SAFE (0-1)
            ext_led_green <= '1'; -- Sabit Yeþil
            motor_speed <= 0;     -- Motor Kapalý
            buzzer <= '0';        -- Sessiz

        elsif gas_value > 1 and gas_value <= 4 then
            -- STATE: WARNING (1-4)
            ext_led_yellow <= w_clk_blink; -- Yanýp Sönen Sarý
            buzzer <= '1';                 -- Sabit Ses
            motor_speed <= 0;              -- Motor Kapalý

        else -- gas_value > 4
            -- STATE: DANGER (>4)
            ext_led_red <= w_clk_blink;    -- Yanýp Sönen Kýrmýzý
            buzzer <= w_clk_blink;         -- Kesik Kesik Ses (Beep Beep)
            
            -- Motor Hýzý Gazla Orantýlý (Min %40, Max %100)
            -- Formül: 40 + (Gaz * 6) -> Gaz 10 ise %100 olur. -- ben deðiþtim 60 a 40 yaptým.
            motor_speed <= 60 + (gas_value * 4); 
        end if;
    end process;

    -- 4. LCD GÜNCELLEME STATE MACHINE -----------------------------
    -- LCD'ye yazýlacak metinleri hazýrla
    process(gas_value)
    begin
        -- Satýr 1: Deðer Gösterimi
        line1_buffer <= "Gas Level: " & int_to_char(gas_value) & "    "; 
        
        -- Satýr 2: Durum Mesajý
        if gas_value <= 1 then
            line2_buffer <= "Status: SAFE    ";
        elsif gas_value <= 4 then
            line2_buffer <= "Gas Increasing! ";
        else
            line2_buffer <= "!!! DANGER !!!  ";
        end if;
    end process;

    -- Ekrana Yazdýrma Süreci
    process(w_clk_1mhz, btnC)
    begin
        if btnC = '1' then
            state <= st_idle;
            refresh_cnt <= 0;
        elsif rising_edge(w_clk_1mhz) then
            
            case state is
                when st_idle =>
                    -- Her ~200ms'de bir ekraný güncelle (1MHz clock -> 200.000 sayým)
                    if refresh_cnt < 200000 then
                        refresh_cnt <= refresh_cnt + 1;
                    else
                        refresh_cnt <= 0;
                        if w_busy = '0' then state <= st_clear; end if;
                    end if;

                when st_clear =>
                    -- Ekraný Temizle (0x01 Komutu)
                    if w_busy = '0' then
                        r_data <= X"01"; r_rs <= '0'; r_start <= '1';
                        state <= st_line1; char_cnt <= 1;
                    else
                        r_start <= '0';
                    end if;

                when st_line1 =>
                    -- 1. Satýrý Yaz
                    if w_busy = '0' and r_start = '0' then
                        if char_cnt <= 16 then
                            r_data <= char_to_hex(line1_buffer(char_cnt));
                            r_rs <= '1'; r_start <= '1'; -- Harf yaz
                            char_cnt <= char_cnt + 1;
                        else
                            -- Satýr bitti, 2. satýra geç (Komut: 0xC0)
                            r_data <= X"C0"; r_rs <= '0'; r_start <= '1';
                            char_cnt <= 1;
                            state <= st_line2;
                        end if;
                    else
                        r_start <= '0';
                    end if;

                when st_line2 =>
                    -- 2. Satýrý Yaz
                    if w_busy = '0' and r_start = '0' then
                        if char_cnt <= 16 then
                            r_data <= char_to_hex(line2_buffer(char_cnt));
                            r_rs <= '1'; r_start <= '1';
                            char_cnt <= char_cnt + 1;
                        else
                            state <= st_idle; -- Bitti, baþa dön
                        end if;
                    else
                        r_start <= '0';
                    end if;

                when others => state <= st_idle;
            end case;
        end if;
    end process;

    -- JA PORT ATAMALARI
    JA(0) <= w_lcd_rs;
    JA(1) <= w_lcd_en;
    JA(2) <= w_lcd_d(0);
    JA(3) <= w_lcd_d(1);
    JA(4) <= w_lcd_d(2);
    JA(5) <= w_lcd_d(3);
    JA(7 downto 6) <= "00";

end Behavioral;